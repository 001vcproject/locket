// Audit R-096: L-03, L-06, L-19, L-20, L-21, L-22, L-23, L-27.
// Synthetic account/data only; the server is faked in-process
// (plus one loopback HTTP server for the real transport bytes).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/settings_store.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/account/auth_page.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_engine.dart';
import 'package:locket/features/account/sync_key_service.dart';
import 'package:material_ui/material_ui.dart';

const _userId = 'user-1';
final _t0 = DateTime.utc(2026, 12, 25, 10);

String _jwt() {
  String part(Object? value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.'
      '${part({'session_id': 'sess-1'})}.sig';
}

/// Fake Supabase: auth token, devices row, and sync_records with
/// the PostgREST filters the engine actually sends (id eq,
/// server_updated_at gte, keyset or=, order, limit).
class _Server {
  final Map<String, Map<String, Object?>> records = {};
  int _tick = 0;
  int syncGetCount = 0;
  int deviceGetCount = 0;
  int syncGetStatus = 200;
  bool revokedAfterFirstDeviceFetch = false;
  String? fixedStamp;
  void Function(int getCount)? onSyncGet;

  String _stamp() =>
      fixedStamp ?? _t0.add(Duration(seconds: ++_tick)).toIso8601String();

  Map<String, Object?> _deviceRow() => {
    'id': 'dev-1',
    'platform': 'android',
    'session_id': 'sess-1',
    'label_ciphertext': 'x',
    'created_at': _t0.toIso8601String(),
    'last_seen_at': _t0.toIso8601String(),
    'revoked_at': revokedAfterFirstDeviceFetch && deviceGetCount > 1
        ? _t0.toIso8601String()
        : null,
  };

  Future<AuthHttpResponse> call(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    if (uri.path == '/auth/v1/token') {
      return AuthHttpResponse(
        200,
        jsonEncode({
          'access_token': _jwt(),
          'refresh_token': 'refresh-1',
          'expires_at': 4102444800,
          'user': {'id': _userId, 'email': 'invited@example.com'},
        }),
      );
    }
    if (uri.path == '/rest/v1/profiles') {
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/auth/v1/logout') {
      return const AuthHttpResponse(204, '');
    }
    if (uri.path == '/rest/v1/devices' && method == 'GET') {
      deviceGetCount++;
      return AuthHttpResponse(200, jsonEncode([_deviceRow()]));
    }
    if (uri.path == '/rest/v1/devices') {
      return AuthHttpResponse(200, jsonEncode([_deviceRow()]));
    }
    if (uri.path == '/rest/v1/sync_records' && method == 'POST') {
      final rows = (jsonDecode(body!) as List).cast<Map<String, Object?>>();
      for (final row in rows) {
        records['${row['collection']}/${row['id']}'] = {
          ...row,
          'server_updated_at': _stamp(),
        };
      }
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/rest/v1/sync_records' && method == 'GET') {
      syncGetCount++;
      onSyncGet?.call(syncGetCount);
      if (syncGetStatus != 200) {
        return AuthHttpResponse(
          syncGetStatus,
          '{"code":"42501","message":"sync_quota_exceeded"}',
        );
      }
      var rows = records.values.toList();
      final idFilter = uri.queryParameters['id'];
      if (idFilter != null && idFilter.startsWith('eq.')) {
        final id = idFilter.substring(3);
        rows = rows.where((r) => r['id'] == id).toList();
      }
      final stampFilter = uri.queryParameters['server_updated_at'];
      if (stampFilter != null) {
        final gte = stampFilter.startsWith('gte.');
        final since = stampFilter.substring(gte ? 4 : 3);
        rows = rows
            .where(
              (r) => gte
                  ? (r['server_updated_at']! as String).compareTo(since) >= 0
                  : (r['server_updated_at']! as String).compareTo(since) > 0,
            )
            .toList();
      }
      final or = uri.queryParameters['or'];
      if (or != null) {
        final match = RegExp(
          r'server_updated_at\.gt\."([^"]+)",'
          r'and\(server_updated_at\.eq\."([^"]+)",id\.gt\."([^"]+)"\)',
        ).firstMatch(or);
        expect(match, isNotNull, reason: 'keyset or= shape: $or');
        final stamp = match!.group(1)!;
        final id = match.group(3)!;
        rows = rows.where((r) {
          final s = r['server_updated_at']! as String;
          return s.compareTo(stamp) > 0 ||
              (s == stamp && (r['id']! as String).compareTo(id) > 0);
        }).toList();
      }
      rows.sort((a, b) {
        final byStamp = (a['server_updated_at']! as String).compareTo(
          b['server_updated_at']! as String,
        );
        return byStamp != 0
            ? byStamp
            : (a['id']! as String).compareTo(b['id']! as String);
      });
      final limit = int.tryParse(uri.queryParameters['limit'] ?? '');
      if (limit != null) rows = rows.take(limit).toList();
      return AuthHttpResponse(200, jsonEncode(rows));
    }
    return const AuthHttpResponse(404, '{}');
  }
}

class _Device {
  _Device(this.server, this.dataKey, {int pullPageSize = 500}) {
    db = LocketDatabase(NativeDatabase.memory());
    auth = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'synthetic-publishable-key',
      ),
      store: MemorySecureStore(),
      transport: server.call,
    );
    keys = SyncKeyService(auth: auth, database: db);
    engine = SyncEngine(
      db: db,
      auth: auth,
      keys: keys,
      connectivity: () async => NetKind.wifi,
      clock: () => _t0.add(const Duration(hours: 1)),
      enableRealtime: false,
      pullPageSize: pullPageSize,
    );
  }

  final _Server server;
  final SyncDataKey dataKey;
  late final LocketDatabase db;
  late final AuthService auth;
  late final SyncKeyService keys;
  late final SyncEngine engine;

  Future<void> signIn() async {
    await auth.signIn('invited@example.com', 'synthetic-pass-1');
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'sync.dataKey.v1.$_userId',
            value: base64Encode(dataKey.bytes),
            updatedAt: _t0,
          ),
        );
  }

  Future<void> addNote(String id, String title, [DateTime? at]) => db
      .into(db.notes)
      .insert(
        NotesCompanion.insert(
          id: id,
          createdAt: at ?? _t0,
          updatedAt: at ?? _t0,
          title: Value(title),
        ),
      );

  Future<String?> noteTitle(String id) async {
    final row = await (db.select(
      db.notes,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row?.title;
  }

  Future<void> addSetting(String key, String value, [DateTime? at]) => db
      .into(db.appSettings)
      .insert(
        AppSettingsCompanion.insert(
          id: 'setting:$key',
          settingKey: key,
          value: value,
          createdAt: at ?? _t0,
          updatedAt: at ?? _t0,
        ),
      );

  Future<String?> settingValue(String key) async {
    final row = await (db.select(
      db.appSettings,
    )..where((t) => t.settingKey.equals(key))).getSingleOrNull();
    return row?.value;
  }
}

AuthService _authWith(AuthTransport transport) => AuthService(
  config: const AuthConfig(
    url: 'https://example.supabase.co',
    publishableKey: 'synthetic-publishable-key',
  ),
  store: MemorySecureStore(),
  transport: transport,
);

void main() {
  late _Server server;
  late SyncDataKey dataKey;
  late _Device a;
  late _Device b;

  setUp(() async {
    server = _Server();
    dataKey = SyncDataKey.generate(Random(7));
    a = _Device(server, dataKey);
    b = _Device(server, dataKey);
    await a.signIn();
    await b.signIn();
    autoSyncSetting.value = true;
    wifiOnlySetting.value = false;
    offlineSimulationSetting.value = false;
    syncStatus.value = const SyncStatus();
  });

  tearDown(() async {
    a.engine.stop();
    b.engine.stop();
    await a.db.close();
    await b.db.close();
    SettingsPersistence.resetForTest();
    offlineSimulationSetting.value = false;
  });

  group('L-03 non-Latin password transport', () {
    test('real transport sends exact UTF-8 bytes', () async {
      final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => http.close(force: true));
      List<int>? received;
      String? contentType;
      http.listen((request) async {
        contentType = request.headers.contentType?.toString();
        received = await request.fold<List<int>>(
          [],
          (all, chunk) => all..addAll(chunk),
        );
        request.response
          ..statusCode = 200
          ..write('{}');
        await request.response.close();
      });
      const password = 'رمز-فارسی-pässword-۱۲۳';
      final body = jsonEncode({'email': 'a@example.com', 'password': password});
      // flutter_test installs a mock HttpClient globally; drop
      // it (and the pooled client) so this hits the real
      // loopback server, then restore it for other tests.
      final previousOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      resetIoAuthTransportForTest();
      addTearDown(() {
        HttpOverrides.global = previousOverrides;
        resetIoAuthTransportForTest();
      });
      final response = await ioAuthTransport(
        'POST',
        Uri.parse('http://127.0.0.1:${http.port}/auth/v1/token'),
        {'Content-Type': 'application/json; charset=utf-8'},
        body,
      );
      expect(response.statusCode, 200);
      expect(utf8.decode(received!), body);
      expect(contentType, contains('charset=utf-8'));
    });

    test('service sends charset and hides raw transport errors', () async {
      Map<String, String>? seenHeaders;
      final ok = _authWith((method, uri, headers, body) async {
        seenHeaders = headers;
        return const AuthHttpResponse(
          400,
          '{"error_code":"invalid_credentials","msg":"no"}',
        );
      });
      await expectLater(
        ok.signIn('a@example.com', 'رمز-فارسی-۱۲۳۴۵'),
        throwsA(isA<AuthException>()),
      );
      expect(seenHeaders!['Content-Type'], 'application/json; charset=utf-8');

      final broken = _authWith(
        (method, uri, headers, body) async =>
            throw ArgumentError('contains رمز-فارسی-۱۲۳۴۵'),
      );
      await expectLater(
        broken.signIn('a@example.com', 'رمز-فارسی-۱۲۳۴۵'),
        throwsA(
          isA<AuthException>()
              .having((e) => e.failure, 'failure', AuthFailure.unknown)
              .having((e) => e.toString(), 'toString', isNot(contains('رمز'))),
        ),
      );
    });
  });

  group('L-27 verifyPassword error mapping', () {
    AuthService responding(int status, String body) => _authWith(
      (method, uri, headers, data) async => AuthHttpResponse(status, body),
    );

    test('only invalid credentials means wrong password', () async {
      expect(
        await responding(
          400,
          '{"error_code":"invalid_credentials"}',
        ).verifyPassword('a@example.com', 'x'),
        isFalse,
      );
      await expectLater(
        responding(429, '{}').verifyPassword('a@example.com', 'x'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.rateLimited,
          ),
        ),
      );
      await expectLater(
        responding(503, '{}').verifyPassword('a@example.com', 'x'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.server,
          ),
        ),
      );
    });

    test('weak password only from its server code', () async {
      await expectLater(
        responding(
          400,
          '{"error_code":"password_expired","msg":"password expired"}',
        ).signIn('a@example.com', 'x'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.unknown,
          ),
        ),
      );
      await expectLater(
        responding(
          400,
          '{"error_code":"weak_password","msg":"weak"}',
        ).signIn('a@example.com', 'x'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.weakPassword,
          ),
        ),
      );
    });
  });

  testWidgets('L-19 no email promise; recovery key explained', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AuthPage(service: _authWith(server.call)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ثبت‌نام'));
    await tester.pumpAndSettle();
    expect(find.text('فرستادن دوباره ایمیل تأیید'), findsNothing);
    await tester.tap(find.text('بازیابی رمز'));
    await tester.pumpAndSettle();
    expect(find.text('فرستادن پیوند بازیابی'), findsNothing);
    expect(find.text('فرستادن دوباره ایمیل تأیید'), findsNothing);
    expect(find.textContaining('ایمیلی فرستاده نمی‌شود'), findsOneWidget);
    expect(find.textContaining('کلید بازیابی'), findsWidgets);
    expect(find.byType(TextField), findsNothing);
  });

  test('L-20 device-local settings never queue, push or apply', () async {
    await a.addSetting('wifi_only', 'true');
    await a.addSetting('text_scale_percent', '160');
    // R-097 M5: hide_amounts is device-local too now.
    await a.addSetting('hide_amounts', 'true');
    await a.addSetting('category_suggest', 'true');
    final result = await a.engine.syncNow(manual: true);
    expect(result.pending, 0);
    // Only the syncable setting was uploaded.
    expect(server.records.length, 1);
    expect(server.records.values.single['collection'], 'app_settings');
    expect(await a.db.select(a.db.syncOutbox).get(), isEmpty);

    // A row an older build already uploaded for a local-only
    // key is ignored on apply, not written over this device.
    await b.addSetting('wifi_only', 'false');
    final row = <String, Object?>{
      'id': 'setting:wifi_only',
      'user_id': null,
      'created_at': _t0.millisecondsSinceEpoch ~/ 1000,
      'updated_at':
          _t0.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000,
      'deleted_at': null,
      'setting_key': 'wifi_only',
      'value': 'true',
    };
    final sid = SyncEngine.serverId(
      _userId,
      'app_settings',
      'setting:wifi_only',
    );
    server.records['app_settings/$sid'] = {
      'user_id': _userId,
      'collection': 'app_settings',
      'id': sid,
      'ciphertext': await dataKey.encryptRecord(
        userId: _userId,
        collection: 'app_settings',
        id: sid,
        version: 1,
        plaintext: {'v': 1, 'schema': b.db.schemaVersion, 'row': row},
      ),
      'client_updated_at': _t0.add(const Duration(days: 1)).toIso8601String(),
      'deleted_at': null,
      'version': 1,
      'server_updated_at': _t0.add(const Duration(days: 1)).toIso8601String(),
    };
    await b.engine.syncNow(manual: true);
    expect(await b.settingValue('wifi_only'), 'false');
    // R-097 M5: hide_amounts no longer travels to device b.
    expect(await b.settingValue('hide_amounts'), isNull);
    expect(await b.settingValue('category_suggest'), 'true');
  });

  test('L-20 stored offline simulation is forced off on load', () async {
    final db = LocketDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db
        .into(db.appSettings)
        .insert(
          AppSettingsCompanion.insert(
            id: 'setting:offline_simulation',
            settingKey: 'offline_simulation',
            value: 'true',
            createdAt: _t0,
            updatedAt: _t0,
          ),
        );
    offlineSimulationSetting.value = true;
    await SettingsPersistence.attach(db);
    expect(offlineSimulationSetting.value, isFalse);
    final row = await (db.select(
      db.appSettings,
    )..where((t) => t.settingKey.equals('offline_simulation'))).getSingle();
    expect(row.value, 'false');
    SettingsPersistence.detach();
  });

  test('L-06 transient apply failure retries next run', () async {
    await a.addNote('note:1', 'یک');
    await a.addNote('note:2', 'دو');
    await a.engine.syncNow(manual: true);

    await b.db.customStatement(
      'CREATE TRIGGER fail_note_insert BEFORE INSERT ON notes '
      "BEGIN SELECT RAISE(ABORT, 'transient'); END;",
    );
    final failed = await b.engine.syncNow(manual: true);
    expect(failed.phase, SyncPhase.error);
    expect(await b.noteTitle('note:1'), isNull);

    await b.db.customStatement('DROP TRIGGER fail_note_insert;');
    final retried = await b.engine.syncNow(manual: true);
    expect(retried.phase, SyncPhase.idle);
    expect(await b.noteTitle('note:1'), 'یک');
    expect(await b.noteTitle('note:2'), 'دو');
  });

  test('L-06 corrupt record quarantined, retried after fix', () async {
    await a.addNote('note:bad', 'خراب');
    await a.addNote('note:good', 'سالم');
    await a.engine.syncNow(manual: true);
    final badKey = server.records.keys.singleWhere(
      (k) =>
          server.records[k]!['id'] ==
          SyncEngine.serverId(_userId, 'notes', 'note:bad'),
    );
    final original = server.records[badKey]!['ciphertext']! as String;
    final mid = original.length ~/ 2;
    server.records[badKey]!['ciphertext'] =
        '${original.substring(0, mid)}'
        '${original[mid] == 'A' ? 'B' : 'A'}'
        '${original.substring(mid + 1)}';

    final first = await b.engine.syncNow(manual: true);
    expect(first.phase, SyncPhase.idle);
    expect(await b.noteTitle('note:good'), 'سالم');
    expect(await b.noteTitle('note:bad'), isNull);
    expect(syncStatus.value.unreadableCount, 1);

    // Sender re-pushes a fixed copy under the same server id;
    // the watermark is already past it, so only the quarantine
    // retry can bring it in.
    server.records[badKey]!['ciphertext'] = original;
    final second = await b.engine.syncNow(manual: true);
    expect(second.phase, SyncPhase.idle);
    expect(await b.noteTitle('note:bad'), 'خراب');
    expect(syncStatus.value.unreadableCount, 0);
  });

  test('L-21 403 without revocation keeps session and key', () async {
    await a.addNote('note:1', 'یک');
    await a.engine.syncNow(manual: true);
    server.syncGetStatus = 403;
    final result = await b.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.error);
    expect(await b.auth.restoreSession(), isNotNull);
    final keyRow =
        await (b.db.select(b.db.appMeta)
              ..where((t) => t.key.equals('sync.dataKey.v1.$_userId')))
            .getSingleOrNull();
    expect(keyRow, isNotNull);
  });

  test('L-21 confirmed revocation still signs out', () async {
    await a.addNote('note:1', 'یک');
    await a.engine.syncNow(manual: true);
    server.syncGetStatus = 403;
    server.revokedAfterFirstDeviceFetch = true;
    server.deviceGetCount = 0;
    final result = await b.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.revoked);
    expect(await b.auth.restoreSession(), isNull);
  });

  test('L-22 keyset paging survives a mid-pull update', () async {
    for (var i = 1; i <= 5; i++) {
      await a.addNote('note:$i', 'یادداشت $i');
    }
    await a.engine.syncNow(manual: true);
    final paged = _Device(server, dataKey, pullPageSize: 2);
    addTearDown(() async {
      paged.engine.stop();
      await paged.db.close();
    });
    await paged.signIn();
    // After the first page, an already-seen row is updated and
    // moves to the end -- the offset-paging skip scenario.
    final firstId =
        (server.records.values.toList()..sort(
              (x, y) => (x['server_updated_at']! as String).compareTo(
                y['server_updated_at']! as String,
              ),
            ))
            .first['id'];
    server.onSyncGet = (count) {
      if (count == 2) {
        final key = server.records.keys.singleWhere(
          (k) => server.records[k]!['id'] == firstId,
        );
        server.records[key]!['server_updated_at'] = _t0
            .add(const Duration(days: 1))
            .toIso8601String();
      }
    };
    server.syncGetCount = 0;
    final result = await paged.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.idle);
    for (var i = 1; i <= 5; i++) {
      expect(await paged.noteTitle('note:$i'), 'یادداشت $i');
    }
  });

  test('L-22 more than a page of equal timestamps all arrive', () async {
    server.fixedStamp = _t0.toIso8601String();
    for (var i = 1; i <= 5; i++) {
      await a.addNote('note:$i', 'یادداشت $i');
    }
    await a.engine.syncNow(manual: true);
    server.fixedStamp = null;
    final paged = _Device(server, dataKey, pullPageSize: 2);
    addTearDown(() async {
      paged.engine.stop();
      await paged.db.close();
    });
    await paged.signIn();
    final result = await paged.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.idle);
    for (var i = 1; i <= 5; i++) {
      expect(await paged.noteTitle('note:$i'), 'یادداشت $i');
    }
  });

  test('L-23 idle run does not rescan; edit and manual do', () async {
    await a.addNote('note:1', 'یک');
    await a.engine.syncNow(manual: true);
    // Settle: the post-push dirty mark causes one rescan.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await a.engine.syncNow();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final settled = a.engine.debugFullScanCount;

    final idle = await a.engine.syncNow();
    expect(idle.phase, SyncPhase.idle);
    expect(idle.pushed, 0);
    expect(a.engine.debugFullScanCount, settled);

    await (a.db.update(a.db.notes)..where((t) => t.id.equals('note:1'))).write(
      NotesCompanion(
        title: const Value('ویرایش'),
        updatedAt: Value(_t0.add(const Duration(minutes: 5))),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final afterEdit = await a.engine.syncNow();
    expect(a.engine.debugFullScanCount, greaterThan(settled));
    expect(afterEdit.pushed, 1);
    await b.engine.syncNow(manual: true);
    expect(await b.noteTitle('note:1'), 'ویرایش');

    final beforeManual = a.engine.debugFullScanCount;
    await a.engine.syncNow(manual: true);
    expect(a.engine.debugFullScanCount, beforeManual + 1);
  });
}
