// Stage 9 capture (R-092): Account & sync S01-S12 + sheet frames.
// Inert unless LOCKET_CAPTURE_DIR is set. Real Vazirmatn loaded.
// Synthetic data only; no prototype sample data.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart' show MemorySecureStore;
import 'package:locket/core/theme.dart';
import 'package:locket/features/account/auth_page.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/device_service.dart';
import 'package:locket/features/account/devices_page.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_engine.dart';
import 'package:locket/features/account/sync_key_service.dart';
import 'package:material_ui/material_ui.dart';

const _session = AuthSession(
  userId: 'user-1',
  email: 'owner@example.com',
  accessToken: 'synthetic-access',
  refreshToken: 'synthetic-refresh',
  expiresAt: 4102444800,
  sessionId: 'session-1',
);

class _Auth extends AuthService {
  _Auth({this.signedIn = false, this.admin = false, this.configured = true})
    : super(
        config: configured
            ? const AuthConfig(
                url: 'https://example.supabase.co',
                publishableKey: 'synthetic-key',
              )
            : const AuthConfig(url: '', publishableKey: ''),
        store: MemorySecureStore(),
        transport: (method, uri, headers, body) async =>
            const AuthHttpResponse(200, '{}'),
      );
  final bool signedIn;
  final bool admin;
  final bool configured;
  @override
  Future<AuthSession?> restoreSession({bool forceRefresh = false}) async =>
      signedIn ? _session : null;
  @override
  Future<String?> fetchRole(AuthSession session) async =>
      admin ? 'admin' : 'user';
  @override
  Future<String> createInvite(AuthSession session, String email) async =>
      'TEST-1234-ABCD';
  @override
  Future<AuthSession> signIn(String email, String password) async =>
      throw const AuthException(AuthFailure.invalidCredentials);
}

class _Keys extends SyncKeyService {
  _Keys(this.state) : super(auth: _Auth(signedIn: true));
  final SyncKeyStatus state;
  @override
  Future<SyncKeyStatus> status(AuthSession session) async => state;
  @override
  Future<SyncDataKey?> cachedKey(String userId) async =>
      SyncDataKey(List<int>.filled(32, 7));
  @override
  Future<SyncKeySetupResult> setupOrUnlock(
    AuthSession session,
    String password,
  ) async => SyncKeySetupResult(
    dataKey: SyncDataKey(List<int>.filled(32, 7)),
    recoveryKeyText: 'ABCD-EFGH-JKMN-PQRS-TUVW-XYZ2-3456',
  );
}

class _Devices extends DeviceService {
  _Devices() : super(auth: _Auth(signedIn: true), store: MemorySecureStore());
  @override
  Future<void> ensureRegistered(
    AuthSession session, {
    SyncDataKey? dataKey,
  }) async {}
  @override
  Future<List<DeviceInfo>> list(
    AuthSession session, {
    SyncDataKey? dataKey,
  }) async => [
    DeviceInfo(
      id: 'd1',
      platform: 'android',
      createdAt: DateTime.utc(2026, 12, 20),
      lastSeenAt: DateTime.utc(2026, 12, 26, 14),
      label: 'گوشی اندروید',
      isCurrent: true,
    ),
    DeviceInfo(
      id: 'd2',
      platform: 'windows',
      createdAt: DateTime.utc(2026, 12, 20),
      lastSeenAt: DateTime.utc(2026, 12, 25, 18),
      label: 'رایانه ویندوز',
    ),
    DeviceInfo(
      id: 'd3',
      platform: 'other',
      createdAt: DateTime.utc(2026, 12, 1),
      lastSeenAt: DateTime.utc(2026, 12, 2),
      label: 'دستگاه دیگر',
      revokedAt: DateTime.utc(2026, 12, 3),
    ),
  ];
}

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage9 captures', (tester) async {
    if (dir == null || dir.isEmpty) return;
    await tester.runAsync(() async {
      final loader = FontLoader('Vazirmatn');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final b = await File('assets/fonts/Vazirmatn-$w.ttf').readAsBytes();
        loader.addFont(Future.value(ByteData.view(b.buffer)));
      }
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      final ib = await File(
        '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes();
      icons.addFont(Future.value(ByteData.view(ib.buffer)));
      await icons.load();
      await Directory(dir).create(recursive: true);
    });

    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final boundary = tester.renderObject(
          find.byType(RepaintBoundary).first,
        ) as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => syncStatus.value = const SyncStatus());

    var seq = 0;
    Widget app(Widget child) => RepaintBoundary(
      child: MaterialApp(
        key: ValueKey(seq++),
        debugShowCheckedModeBanner: false,
        theme: locketTheme(),
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );

    AuthPage page({
      bool admin = false,
      SyncKeyStatus state = SyncKeyStatus.ready,
    }) => AuthPage(
      key: UniqueKey(),
      service: _Auth(signedIn: true, admin: admin),
      syncKeys: _Keys(state),
      devices: _Devices(),
    );

    // S01 sign in + error, S02 register, S03 reset.
    await tester.pumpWidget(app(AuthPage(service: _Auth())));
    await tester.pumpAndSettle();
    await shot('s01-signin');
    await tester.enterText(find.byType(TextField).first, 'owner@example.com');
    await tester.enterText(find.byType(TextField).last, 'synthetic-pass-1');
    await tester.tap(find.text('ورود').last);
    await tester.pumpAndSettle();
    await shot('s01-error');
    await tester.tap(find.text('ثبت‌نام'));
    await tester.pumpAndSettle();
    await shot('s02-register');
    await tester.tap(find.text('بازیابی رمز'));
    await tester.pumpAndSettle();
    await shot('s03-reset');

    // S04 unconfigured.
    await tester.pumpWidget(app(AuthPage(service: _Auth(configured: false))));
    await tester.pumpAndSettle();
    await shot('s04-unconfigured');

    // S04/S05 signed-in admin, sync ok; then offline.
    syncStatus.value = SyncStatus(
      phase: SyncPhase.idle,
      lastSyncAt: DateTime.utc(2026, 12, 26, 14, 15),
    );
    await tester.pumpWidget(app(page(admin: true)));
    await tester.pumpAndSettle();
    await shot('s04-admin');
    syncStatus.value = const SyncStatus(phase: SyncPhase.offline);
    await tester.pumpAndSettle();
    await shot('s05-offline');
    syncStatus.value = const SyncStatus(phase: SyncPhase.idle, pendingCount: 3);
    await tester.pumpAndSettle();
    await shot('s05-queued');
    syncStatus.value = const SyncStatus();

    // S10 invite code created.
    await tester.pumpWidget(app(page(admin: true)));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'guest@example.com');
    await tester.tap(find.text('ساختن کد دعوت'));
    await tester.pumpAndSettle();
    await shot('s10-invite');

    // S06 setup + locked.
    await tester.pumpWidget(app(page(state: SyncKeyStatus.needsSetup)));
    await tester.pumpAndSettle();
    await shot('s06-setup');
    await tester.pumpWidget(app(page(state: SyncKeyStatus.locked)));
    await tester.pumpAndSettle();
    await shot('s06-locked');

    // S07 recovery key + S08 leave sheet (via back).
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => page(state: SyncKeyStatus.needsSetup),
                  ),
                ),
                child: const Text('باز کن'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'synthetic-pass-1');
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.text('راه‌اندازی رمزنگاری همگام‌سازی'));
    await tester.pumpAndSettle();
    await shot('s07-recovery');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await shot('s08-leave');
    await tester.tap(find.text('می‌مانم و ذخیره می‌کنم'));
    await tester.pumpAndSettle();

    // S09 account switch blocked + confirm sheet.
    syncStatus.value = const SyncStatus(phase: SyncPhase.accountSwitchBlocked);
    await tester.pumpWidget(app(page()));
    await tester.pumpAndSettle();
    await shot('s09-blocked');
    await tester.tap(find.text('داده‌های این دستگاه پاک شود'));
    await tester.pumpAndSettle();
    await shot('s09-confirm-wipe');
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    syncStatus.value = const SyncStatus();

    // S11 devices + S12 menu sheet frames (motion).
    await tester.pumpWidget(
      app(
        DevicesPage(
          service: _Auth(signedIn: true),
          devices: _Devices(),
          syncKeys: _Keys(SyncKeyStatus.ready),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('s11-devices');
    await tester.tap(find.text('رایانه ویندوز'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await shot('sheet-1');
    await tester.pump(const Duration(milliseconds: 160));
    await shot('sheet-2');
    await tester.pumpAndSettle();
    await shot('s12-menu');
    await tester.tap(find.text('تغییر نام'));
    // Autofocused field cursor blinks forever; fixed pumps.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shot('s12-rename');
  });
}
