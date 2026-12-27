import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import '../../core/settings.dart';
import 'auth_service.dart';
import 'device_service.dart';
import 'sync_crypto.dart';
import 'sync_key_service.dart';
import 'sync_realtime.dart';

/// Offline queue + encrypted sync engine (step 8.4, R-006,
/// R-020, R-048; decision D-021).
///
/// Change tracking diffs the 14 syncable tables against the
/// last-synced shadow (`sync_shadow`), so offline edits, hard
/// deletes and backup restores are detected with no triggers and
/// remote applies never echo back. Detected changes are written
/// to the persistent offline queue (`sync_outbox`) before any
/// network attempt, then pushed as AES-256-GCM envelopes (8.3) in
/// batches; the server only ever sees ciphertext (D-018).
/// Phone-only tables (sms_inbox_items, sync_outbox, app_meta,
/// sync_shadow) have no collection and can never be queued, so
/// raw SMS never leaves the phone (R-047).
///
/// Conflict rule (documented, deterministic): last writer wins
/// by the record's client edit stamp (`updated_at`), then by
/// sync version, then tombstone over alive, then payload hash.
/// A delete therefore never resurrects from an older edit, and a
/// genuinely later edit (e.g. restoring from trash) wins over an
/// older tombstone. Pull runs before push so a stale offline
/// device cannot blindly overwrite newer server state; a race
/// during push converges on the next pull because the losing
/// side re-pushes with a higher version.
///
/// Settings gates: offline simulation pretends there is no
/// network, Wi-Fi-only waits for Wi-Fi (unknown transport, e.g.
/// wired Windows, does not block), and auto-sync off means only
/// the manual button syncs. Failures retry with backoff; the
/// queue and shadow survive restarts inside the encrypted DB.
enum SyncPhase {
  idle,
  syncing,
  offline,
  waitingWifi,
  notSignedIn,
  locked,
  revoked,
  error,

  /// Step 8.6: a different account signed in while this device
  /// holds the previous account's data. Nothing syncs until the
  /// owner chooses merge vs wipe on the account page.
  accountSwitchBlocked,
}

enum SyncErrorKind { offline, server, corrupted, unknown }

class SyncStatus {
  const SyncStatus({
    this.phase = SyncPhase.idle,
    this.pendingCount = 0,
    this.lastSyncAt,
    this.errorKind,
    this.unreadableCount = 0,
    this.oversizeCount = 0,
  });

  final SyncPhase phase;
  final int pendingCount;
  final DateTime? lastSyncAt;
  final SyncErrorKind? errorKind;

  /// Records skipped as unreadable in the last pull (step 8.6
  /// quarantine): one corrupt record must never wedge all sync.
  final int unreadableCount;

  /// R-097 H3: local records too large for the server cap.
  /// They stay queued and counted here, never silently dropped.
  final int oversizeCount;

  SyncStatus copyWith({
    SyncPhase? phase,
    int? pendingCount,
    DateTime? lastSyncAt,
    SyncErrorKind? errorKind,
    int? unreadableCount,
    int? oversizeCount,
    bool clearError = false,
  }) => SyncStatus(
    phase: phase ?? this.phase,
    pendingCount: pendingCount ?? this.pendingCount,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    errorKind: clearError ? null : (errorKind ?? this.errorKind),
    unreadableCount: unreadableCount ?? this.unreadableCount,
    oversizeCount: oversizeCount ?? this.oversizeCount,
  );
}

/// Live sync status for the account page / settings.
final syncStatus = ValueNotifier<SyncStatus>(const SyncStatus());

/// Bumped after remote changes were applied locally, so the
/// shell can rebuild tab pages that load in initState.
final syncAppliedRevision = ValueNotifier<int>(0);

enum NetKind { wifi, cellular, none, unknown }

typedef ConnectivityProbe = Future<NetKind> Function();

Future<NetKind> _platformConnectivity() async {
  try {
    final results = await Connectivity().checkConnectivity();
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      return NetKind.wifi;
    }
    if (results.contains(ConnectivityResult.mobile)) {
      return NetKind.cellular;
    }
    if (results.contains(ConnectivityResult.none)) return NetKind.none;
    return NetKind.unknown;
  } catch (_) {
    return NetKind.unknown;
  }
}

class SyncRunResult {
  const SyncRunResult({
    required this.phase,
    this.pushed = 0,
    this.applied = 0,
    this.pending = 0,
    this.oversize = 0,
  });

  final SyncPhase phase;
  final int pushed;
  final int applied;
  final int pending;
  final int oversize;
}

class _Change {
  _Change({
    required this.collection,
    required this.id,
    required this.payload,
    required this.hash,
    required this.updatedAt,
    required this.deleted,
    required this.version,
  });

  final String collection;
  final String id;

  /// Plaintext payload map encrypted before upload.
  final Map<String, Object?> payload;
  final String hash;
  final DateTime updatedAt;
  final bool deleted;
  final int version;
}

class _UnsupportedRecord implements Exception {
  const _UnsupportedRecord();
}

class _Shadow {
  _Shadow(this.hash, this.version, this.updatedAt, this.deleted);
  final String hash;
  final int version;
  final DateTime updatedAt;
  final bool deleted;
}

class SyncEngine {
  SyncEngine({
    required this._db,
    required this._auth,
    required this._keys,
    ConnectivityProbe? connectivity,
    DateTime Function()? clock,
    this.onApplied,
    this.enableRealtime = true,
    DeviceService? devices,
    @visibleForTesting this.pullPageSize = _defaultPullPageSize,
  }) : _connectivity = connectivity ?? _platformConnectivity,
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _devicesOverride = devices;

  final LocketDatabase _db;
  final AuthService _auth;
  final SyncKeyService _keys;
  final ConnectivityProbe _connectivity;
  final DateTime Function() _clock;

  /// Called after remote changes landed locally (badges,
  /// settings and reminder schedules refresh in the shell).
  final Future<void> Function()? onApplied;
  final bool enableRealtime;

  /// Records per pull page. Injectable only so tests can page
  /// with a handful of records instead of 500 (L-22).
  final int pullPageSize;
  final DeviceService? _devicesOverride;
  late final DeviceService _devices =
      _devicesOverride ?? DeviceService(auth: _auth, database: _db);

  static const _batchSize = 100;
  static const _defaultPullPageSize = 200;

  /// R-097 H2: byte budgets, not just row counts. One record may
  /// carry ~4 MiB of ciphertext, so a 100-row push batch could
  /// be 400 MB and a 500-row pull page 2 GB. Push flushes at
  /// ~1.5 MB of ciphertext; pull adapts its page size down when
  /// a page body exceeds ~2 MB (and back up when small).
  static const _pushByteBudget = 1536 * 1024;
  static const _pullByteBudget = 2 * 1024 * 1024;
  static const _maxCiphertextChars = 4194304;

  /// One run at a time across every engine instance (shell
  /// periodic/realtime + account-page manual): concurrent runs
  /// race queue/shadow/watermark writes (phase-8 audit).
  static Future<SyncRunResult>? _inFlight;
  static Future<SyncRunResult>? _queuedRun;
  static bool _queuedManual = false;
  int _runUnreadable = 0;
  int _runOversize = 0;
  bool _started = false;
  int _generation = 0;

  /// Every live engine (shell + manual account-page runs), so
  /// app lock can stop all of them, not just the shell's (8.6).
  static final Set<SyncEngine> _live = {};

  static void stopAll() {
    for (final engine in _live.toList()) {
      engine.stop();
    }
  }

  /// R-097 M1/M34: wait for any in-flight/queued run to settle
  /// (app lock closes the database only after this, bounded by
  /// the caller's timeout).
  static Future<void> quiesce() async {
    for (final run in [_inFlight, _queuedRun]) {
      if (run == null) continue;
      try {
        await run;
      } catch (_) {}
    }
  }

  /// Derived local-only columns excluded from sync payloads and
  /// hashes (step 10.2): bank_transactions.chain_seq is ordering
  /// each device recomputes by reconciliation; syncing it made
  /// every reconcile re-push the account history.
  static const _derivedColumns = <String, Set<String>>{
    'bank_transactions': {'chain_seq'},
  };

  /// L-20: device-local settings. These describe this device
  /// (its SMS permission, network, screen and accessibility
  /// choices, and a developer test switch), so they must never
  /// travel to another device: changing text size on Windows
  /// must not change the phone. They are excluded from scan
  /// (never queued) and from apply (a row another build already
  /// uploaded is ignored, not deleted server-side), with no
  /// schema change. Other settings still sync as before.
  static const localOnlySettingKeys = <String>{
    'sms_tracking',
    'wifi_only',
    'auto_sync',
    'text_scale_percent',
    'reduce_motion',
    'offline_simulation',
    // R-097 M5: appearance/privacy/notification/clipboard
    // posture is per-device too (hide-amounts on the phone must
    // not hide Windows, silent notifications describe this
    // device's shade, clipboard clear is a local security
    // choice). Category/transfer preferences still sync.
    'hide_amounts',
    'reduce_transparency',
    'silent_notifications',
    'clipboard_clear',
  };

  static bool _isLocalOnlySetting(
    String collection,
    String id, [
    Map<String, Object?>? row,
  ]) {
    if (collection != 'app_settings') return false;
    final key = row?['setting_key'];
    if (key is String) return localOnlySettingKeys.contains(key);
    // Tombstones carry only the deterministic row id.
    return id.startsWith('setting:') &&
        localOnlySettingKeys.contains(id.substring('setting:'.length));
  }

  static Map<String, Object?> _stripDerived(
    String collection,
    Map<String, Object?> row,
  ) {
    final derived = _derivedColumns[collection];
    if (derived == null) return row;
    return {
      for (final e in row.entries)
        if (!derived.contains(e.key)) e.key: e.value,
    };
  }

  /// Schema shape is fixed for the life of the process; caching
  /// avoids 14 PRAGMA round-trips per scan/apply (step 10.2).
  Map<String, List<String>>? _columnsCache;
  Map<String, Map<String, String>>? _typesCache;
  Map<String, Set<String>>? _notNullCache;
  DateTime? _lastPushAt;
  bool _repairQueued = false;

  Timer? _periodic;
  Timer? _retry;
  Timer? _debounce;

  // L-23 dirty-flag scan: the periodic run used to SELECT *
  // every syncable table and hash every row every minute, even
  // idle. Now a tableUpdates watch marks the engine dirty on
  // any local write to a syncable table, and an idle run reuses
  // the last scan's queue instead of rescanning. Safety nets,
  // because not every write fires tableUpdates (backup restore
  // and this engine's own apply use custom SQL): the first scan
  // of an engine is always full, a manual sync always scans
  // full, and a full rescan happens at least every
  // _fullScanInterval even when nothing marked dirty -- so a
  // missed signal delays detection by minutes, never loses it.
  static const _fullScanInterval = Duration(minutes: 15);
  bool _dirty = true;
  List<_Change>? _cachedChanges;
  DateTime? _lastFullScanAt;
  StreamSubscription<Set<TableUpdate>>? _dirtyWatch;
  int _fullScanCount = 0;

  /// Full scans performed by this engine (L-23 test hook: an
  /// idle run must not increase it).
  @visibleForTesting
  int get debugFullScanCount => _fullScanCount;

  void _ensureDirtyWatch() {
    if (_dirtyWatch != null) return;
    try {
      _dirtyWatch = _db
          .tableUpdates(
            TableUpdateQuery.onAllTables([
              for (final table in _db.allTables)
                if (syncCollections.contains(table.actualTableName)) table,
            ]),
          )
          .listen((_) => _dirty = true, onError: (_) => _dirty = true);
    } catch (_) {
      // No watch: every run simply rescans (the old behavior).
      _dirty = true;
    }
  }

  int _failures = 0;
  SyncRealtime? _realtime;
  String? _realtimeUserId;

  /// Begin automatic sync: one run now, a queue check every
  /// minute, and a realtime subscription once signed in.
  void start() {
    _live.add(this);
    _ensureDirtyWatch();
    if (_started) return;
    _started = true;
    _periodic = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(syncNow());
    });
    unawaited(syncNow());
  }

  /// R-078 battery: backgrounding pauses the periodic check and
  /// the realtime socket; resume catches up immediately.
  void pause() {
    if (!_started) return;
    _periodic?.cancel();
    _periodic = null;
    _retry?.cancel();
    _realtime?.stop();
    _realtime = null;
    _realtimeUserId = null;
  }

  void resume() {
    if (!_started || _periodic != null) return;
    _periodic = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(syncNow());
    });
    unawaited(syncNow());
  }

  void stop() {
    _live.remove(this);
    _dirtyWatch?.cancel();
    _dirtyWatch = null;
    _generation++;
    _started = false;
    _periodic?.cancel();
    _retry?.cancel();
    _debounce?.cancel();
    _realtime?.stop();
    _realtime = null;
    _realtimeUserId = null;
  }

  /// A remote change arrived (realtime) or connectivity may have
  /// returned: pull soon, debounced.
  void nudge() {
    // Realtime echoes our own push back to us; a nudge inside
    // the push window is that echo, not a peer change. A real
    // peer change in the same window is caught by the periodic
    // run a minute later (step 10.2).
    final pushedAt = _lastPushAt;
    if (pushedAt != null &&
        _clock().difference(pushedAt) < const Duration(seconds: 2)) {
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(syncNow());
    });
  }

  Future<SyncRunResult> syncNow({bool manual = false}) async {
    _live.add(this);
    _ensureDirtyWatch();
    if (!manual && !autoSyncSetting.value) {
      return const SyncRunResult(phase: SyncPhase.idle);
    }
    final inFlight = _inFlight;
    if (inFlight != null) {
      // Serialize instead of dropping the wakeup: after the
      // current run, run once more so manual/realtime changes
      // are not lost (phase-8 audit). R-097 M1: coalesce every
      // waiter into that ONE follow-up run -- N realtime nudges
      // used to queue N full runs back to back.
      _queuedManual = _queuedManual || manual;
      return _queuedRun ??= () async {
        try {
          await inFlight;
        } catch (_) {}
        _queuedRun = null;
        final queuedManual = _queuedManual;
        _queuedManual = false;
        return syncNow(manual: queuedManual);
      }();
    }
    _runUnreadable = 0;
    _runOversize = 0;
    final future = _run(manual: manual);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight, future)) _inFlight = null;
    }
  }

  Future<SyncRunResult> _run({required bool manual}) async {
    // Queue first: offline edits must be recorded even when the
    // network, session or key is unavailable right now. A
    // manual sync always scans full (L-23): the owner pressed
    // the button, and writes that bypass tableUpdates (backup
    // restore) are picked up here at the latest.
    var changes = await _scanAndQueue(force: manual);
    _setStatus(pendingCount: changes.length);

    if (!_auth.isConfigured) {
      return _finish(SyncPhase.notSignedIn, changes.length);
    }
    if (offlineSimulationSetting.value) {
      return _finish(SyncPhase.offline, changes.length);
    }
    final net = await _connectivity();
    if (net == NetKind.none) {
      return _finish(SyncPhase.offline, changes.length);
    }
    if (wifiOnlySetting.value && net == NetKind.cellular) {
      return _finish(SyncPhase.waitingWifi, changes.length);
    }

    final session = await _auth.restoreSession();
    if (session == null) {
      _realtime?.stop();
      _realtime = null;
      _realtimeUserId = null;
      return _finish(SyncPhase.notSignedIn, changes.length);
    }
    if (await _accountSwitchBlocked(session.userId)) {
      return _finish(SyncPhase.accountSwitchBlocked, changes.length);
    }
    if (await _bindAccount(session.userId)) {
      // Binding wiped shadow+queue (first sign-in / account
      // switch): the pre-bind scan's queue rows are gone, so
      // re-queue before pushing or a failed push loses the
      // offline queue record (step 10.2 scan reduction).
      changes = await _scanAndQueue(force: true);
    }
    final dataKey = await _keys.cachedKey(session.userId);
    // Step 8.5: register this device for the session and check
    // revocation before any sync data moves. Server RLS enforces
    // the same rule; this check lets the app stop cleanly, drop
    // the cached key and sign out with an honest message. A
    // device revoked while offline learns it here on reconnect.
    try {
      await _devices.ensureRegistered(session, dataKey: dataKey);
    } on AuthException catch (e) {
      if (e.failure == AuthFailure.deviceRevoked) {
        return _handleRevoked(session, changes.length);
      }
      return _fail(
        e.failure == AuthFailure.offline
            ? SyncErrorKind.offline
            : SyncErrorKind.server,
        changes.length,
      );
    }
    if (dataKey == null) {
      // Signed in but encryption not set up / not unlocked on
      // this device: the account page guides the owner; nothing
      // may upload without the data key.
      return _finish(SyncPhase.locked, changes.length);
    }

    _setStatus(phase: SyncPhase.syncing, clearError: true);
    final generation = _generation;
    try {
      _repairQueued = false;
      var applied = await _pull(session, dataKey, generation);
      if (generation != _generation) {
        // App locked mid-run: stop before pushing anything else.
        return _finish(SyncPhase.idle, changes.length);
      }
      // Step 10.2: one full scan per run is enough when the pull
      // applied nothing (the first scan is still current); the
      // old code scanned three times and hashed every row each
      // time, every minute, even when idle.
      final fresh = (applied > 0 || _repairQueued)
          ? await _scanAndQueue(force: true)
          : changes;
      final pushed = await _push(session, dataKey, fresh, generation);
      if (pushed > 0) {
        // The cached queue no longer describes pending work;
        // the next run rescans once and then goes idle (L-23).
        _dirty = true;
      }
      if (pushed > 0) _lastPushAt = _clock();
      if (pushed > 0 && generation == _generation) {
        // Catch anything another device pushed while we did.
        final more = await _pull(session, dataKey, generation);
        if (more > 0) _dirty = true;
        applied += more;
      }
      final pending = fresh.length - pushed;
      _failures = 0;
      _retry?.cancel();
      await _setMeta(
        'sync.lastSyncAt.${session.userId}',
        _clock().toIso8601String(),
      );
      _setStatus(
        phase: SyncPhase.idle,
        pendingCount: pending,
        lastSyncAt: _clock(),
        clearError: true,
        oversizeCount: _runOversize,
      );
      if (applied > 0) {
        syncAppliedRevision.value++;
        await onApplied?.call();
      }
      _ensureRealtime(session);
      return SyncRunResult(
        phase: SyncPhase.idle,
        pushed: pushed,
        applied: applied,
        pending: pending,
        oversize: _runOversize,
      );
    } on AuthException catch (e) {
      if (e.failure == AuthFailure.deviceRevoked) {
        return _handleRevoked(session, changes.length);
      }
      final kind = e.failure == AuthFailure.offline
          ? SyncErrorKind.offline
          : SyncErrorKind.server;
      return _fail(kind, changes.length);
    } on SyncCryptoException {
      return _fail(SyncErrorKind.corrupted, changes.length);
    } catch (_) {
      return _fail(SyncErrorKind.unknown, changes.length);
    }
  }

  /// This device was revoked from another device (step 8.5):
  /// stop realtime, drop the cached sync key and sign out
  /// locally. Local data stays on the device (per-device PIN
  /// lock untouched, R-019); queued changes stay queued and can
  /// sync after signing in again with the account password.
  Future<SyncRunResult> _handleRevoked(AuthSession session, int pending) async {
    _realtime?.stop();
    _realtime = null;
    _realtimeUserId = null;
    _retry?.cancel();
    await _keys.clearCachedKey(session.userId);
    await _auth.signOut();
    _setStatus(phase: SyncPhase.revoked, pendingCount: pending);
    return SyncRunResult(phase: SyncPhase.revoked, pending: pending);
  }

  SyncRunResult _finish(SyncPhase phase, int pending) {
    _setStatus(phase: phase, pendingCount: pending);
    return SyncRunResult(phase: phase, pending: pending);
  }

  SyncRunResult _fail(SyncErrorKind kind, int pending) {
    _failures++;
    _setStatus(
      phase: kind == SyncErrorKind.offline
          ? SyncPhase.offline
          : SyncPhase.error,
      pendingCount: pending,
      errorKind: kind,
    );
    if (_started) {
      // 15s, 30s, 60s ... capped at 10 minutes.
      final seconds = _failures >= 6 ? 600 : 15 << (_failures - 1);
      _retry?.cancel();
      _retry = Timer(Duration(seconds: seconds), () {
        unawaited(syncNow());
      });
    }
    return SyncRunResult(phase: syncStatus.value.phase, pending: pending);
  }

  void _setStatus({
    SyncPhase? phase,
    int? pendingCount,
    DateTime? lastSyncAt,
    SyncErrorKind? errorKind,
    int? unreadableCount,
    int? oversizeCount,
    bool clearError = false,
  }) {
    syncStatus.value = syncStatus.value.copyWith(
      phase: phase,
      pendingCount: pendingCount,
      lastSyncAt: lastSyncAt,
      errorKind: errorKind,
      unreadableCount: unreadableCount,
      oversizeCount: oversizeCount,
      clearError: clearError,
    );
  }

  void _ensureRealtime(AuthSession session) {
    if (!enableRealtime || !_started) return;
    if (_realtimeUserId == session.userId && _realtime != null) return;
    _realtime?.stop();
    _realtimeUserId = session.userId;
    _realtime = SyncRealtime(
      projectUrl: _auth.projectUrl,
      publishableKey: _auth.publishableKey,
      userId: session.userId,
      accessToken: () async => (await _auth.restoreSession())?.accessToken,
      onRemoteChange: nudge,
    )..start();
  }

  /// The shadow/queue describe one account's server state. A
  /// different account signing in on this device starts clean,
  /// so nothing is silently assumed already synced.
  Future<bool> _bindAccount(String userId) async {
    final owner = await _getMeta('sync.ownerUserId');
    if (owner == userId) return false;
    await _db.transaction(() async {
      await _db.delete(_db.syncShadow).go();
      await _db.delete(_db.syncOutbox).go();
    });
    // Clear both sides: returning to a previously synced account
    // must full-pull, not resume from its stale watermark after
    // the shadow was wiped (phase-8 audit).
    for (final id in [owner, userId]) {
      if (id == null) continue;
      await (_db.delete(_db.appMeta)..where(
            (t) =>
                t.key.equals('sync.watermark.$id') |
                t.key.equals('sync.lastSyncAt.$id'),
          ))
          .go();
    }
    await _setMeta('sync.ownerUserId', userId);
    return true;
  }

  /// Content tables whose presence means this device holds a
  /// previous account's real data (seeded settings/categories
  /// alone never block an account switch).
  static const _contentTables = [
    'sms_senders',
    'bank_accounts',
    'bank_transactions',
    'balance_discrepancies',
    'notes',
    'note_checklist_items',
    'reminders',
    'obligations',
    'obligation_payments',
    'vault_items',
    'category_learnings',
    'link_rejections',
  ];

  Future<bool> _accountSwitchBlocked(String userId) async {
    final owner = await _getMeta('sync.ownerUserId');
    if (owner == null || owner == userId) return false;
    // R-097 M3: held pending SMS is the previous account's data
    // too. It used to slip past this check (content tables only)
    // and, once approved, sync into the new account.
    final pendingSms = await _db
        .customSelect('SELECT 1 FROM sms_inbox_items LIMIT 1;')
        .get();
    if (pendingSms.isNotEmpty) return true;
    for (final table in _contentTables) {
      final rows = await _db
          .customSelect('SELECT 1 FROM "$table" LIMIT 1;')
          .get();
      if (rows.isNotEmpty) return true;
    }
    // Seeded categories/settings carry a fixed 2020 stamp; any
    // newer row is the previous account's own data.
    final seedStamp = DateTime.utc(2021).millisecondsSinceEpoch ~/ 1000;
    for (final table in ['tx_categories', 'app_settings']) {
      // L-20: device-local settings are this device's own, not
      // the previous account's data, so they never block a
      // switch (their stamps move whenever the owner toggles
      // e.g. Wi-Fi-only on this device).
      final localKeys = localOnlySettingKeys.map((k) => "'$k'").join(', ');
      final rows = await _db
          .customSelect(
            table == 'app_settings'
                ? 'SELECT 1 FROM "$table" WHERE updated_at > ? '
                      'AND setting_key NOT IN ($localKeys) LIMIT 1;'
                : 'SELECT 1 FROM "$table" WHERE updated_at > ? LIMIT 1;',
            variables: [Variable<int>(seedStamp)],
          )
          .get();
      if (rows.isNotEmpty) return true;
    }
    return false;
  }

  /// Owner decision for a blocked account switch (step 8.6):
  /// [merge] uploads this device's existing data into the new
  /// account; otherwise the local syncable data is wiped first
  /// so the new account starts from its own server state. Other
  /// accounts' cached data keys are dropped either way.
  Future<void> resolveAccountSwitch({required bool merge}) async {
    final session = await _auth.restoreSession();
    if (session == null) return;
    if (!merge) {
      await _db.transaction(() async {
        for (final table in syncCollections) {
          await _db.customStatement('DELETE FROM "$table";');
        }
        // Pending parsed SMS belongs to the previous account too:
        // approving it later would sync it into the new account.
        await _db.customStatement('DELETE FROM sms_inbox_items;');
      });
    }
    _dirty = true;
    await _keys.clearOtherCachedKeys(keepUserId: session.userId);
    await _bindAccount(session.userId);
    await syncNow(manual: true);
  }

  // ------------------------------------------------------------------
  // Change tracking

  Future<Map<String, List<String>>> _tableColumns() async {
    final cached = _columnsCache;
    if (cached != null) return cached;
    final columns = <String, List<String>>{};
    final types = <String, Map<String, String>>{};
    final notNull = <String, Set<String>>{};
    for (final table in syncCollections) {
      final info = await _db.customSelect('PRAGMA table_info("$table");').get();
      columns[table] = [for (final c in info) c.read<String>('name')];
      types[table] = {
        for (final c in info) c.read<String>('name'): c.read<String>('type'),
      };
      notNull[table] = {
        for (final c in info)
          if (c.read<int>('notnull') == 1) c.read<String>('name'),
      };
    }
    _typesCache = types;
    _notNullCache = notNull;
    return _columnsCache = columns;
  }

  Future<Map<String, _Shadow>> _shadow() async {
    final rows = await _db.select(_db.syncShadow).get();
    return {
      for (final r in rows)
        '${r.collection}/${r.entityId}': _Shadow(
          r.payloadHash,
          r.version,
          r.clientUpdatedAt.toUtc(),
          r.deleted,
        ),
    };
  }

  /// Diff live tables against the shadow, persist the result as
  /// the offline queue, and return the pending changes.
  ///
  /// L-23: unless [force], an engine with no local writes since
  /// its last full scan (and a recent one) returns the cached
  /// queue without touching the tables -- the idle periodic run
  /// no longer reads and hashes every row every minute.
  Future<List<_Change>> _scanAndQueue({bool force = false}) async {
    final cached = _cachedChanges;
    final lastFull = _lastFullScanAt;
    if (!force &&
        !_dirty &&
        cached != null &&
        lastFull != null &&
        _clock().difference(lastFull) < _fullScanInterval) {
      return List.of(cached);
    }
    // Clear before scanning: a write landing mid-scan fires the
    // watch and re-dirties, so it is caught by the next run
    // instead of being silently folded into this scan's cache.
    _dirty = false;
    _fullScanCount++;
    try {
      final changes = await _fullScanAndQueue();
      _cachedChanges = changes;
      _lastFullScanAt = _clock();
      return List.of(changes);
    } catch (_) {
      _dirty = true;
      rethrow;
    }
  }

  Future<List<_Change>> _fullScanAndQueue() async {
    final columns = await _tableColumns();
    final shadow = await _shadow();
    final changes = <_Change>[];
    final seen = <String>{};

    for (final collection in syncCollections) {
      final cols = columns[collection]!;
      final rows = await _db.customSelect('SELECT * FROM "$collection";').get();
      for (final row in rows) {
        final map = _stripDerived(collection, <String, Object?>{
          for (final col in cols) col: _encodeCell(row.data[col]),
        });
        final id = map['id'];
        if (id is! String) continue;
        final key = '$collection/$id';
        seen.add(key);
        // L-20: device-local settings are never queued. They
        // still count as seen so a stale shadow row for one is
        // not mistaken for a hard delete below.
        if (_isLocalOnlySetting(collection, id, map)) continue;
        final hash = _payloadHash(map);
        final known = shadow[key];
        if (known != null && known.hash == hash) continue;
        changes.add(
          _Change(
            collection: collection,
            id: id,
            payload: {'v': 1, 'schema': _db.schemaVersion, 'row': map},
            hash: hash,
            updatedAt: _rowStamp(map),
            deleted: map['deleted_at'] != null,
            version: (known?.version ?? 0) + 1,
          ),
        );
      }
    }
    final queued = {
      for (final r in await _db.select(_db.syncOutbox).get())
        '${r.entityType}/${r.entityId}': r,
    };
    // Hard deletes: in the shadow, gone locally, not already a
    // synced tombstone.
    for (final entry in shadow.entries) {
      if (seen.contains(entry.key) || entry.value.deleted) continue;
      final slash = entry.key.indexOf('/');
      final collection = entry.key.substring(0, slash);
      final id = entry.key.substring(slash + 1);
      // L-20: a vanished device-local setting is not a delete
      // to propagate; its stale shadow row is simply ignored.
      if (_isLocalOnlySetting(collection, id)) continue;
      final payload = <String, Object?>{
        'v': 1,
        'schema': _db.schemaVersion,
        'tombstone': true,
        'id': id,
      };
      changes.add(
        _Change(
          collection: collection,
          id: id,
          payload: payload,
          hash: _payloadHash(payload),
          // First-detected deletion time, not reconnect time: a
          // delete made offline must not outrank a genuinely
          // later edit from another device (phase-8 audit).
          updatedAt: queued[entry.key]?.createdAt.toUtc() ?? _clock(),
          deleted: true,
          version: entry.value.version + 1,
        ),
      );
    }

    await _persistQueue(changes);
    return changes;
  }

  Future<void> _persistQueue(List<_Change> changes) async {
    final existing = await _db.select(_db.syncOutbox).get();
    // Step 10.2: unchanged queue = no delete/reinsert write
    // transaction (an fsync every minute while idle before).
    if (existing.length == changes.length) {
      final byKey = {
        for (final r in existing) '${r.entityType}/${r.entityId}': r.payload,
      };
      var same = true;
      for (final change in changes) {
        if (byKey['${change.collection}/${change.id}'] != change.hash) {
          same = false;
          break;
        }
      }
      if (same) return;
    }
    final attempts = {
      for (final r in existing) '${r.entityType}/${r.entityId}': r,
    };
    final now = _clock();
    await _db.transaction(() async {
      await _db.delete(_db.syncOutbox).go();
      for (final change in changes) {
        final prior = attempts['${change.collection}/${change.id}'];
        await _db
            .into(_db.syncOutbox)
            .insert(
              SyncOutboxCompanion.insert(
                id: 'outbox:${change.collection}:${change.id}',
                entityType: change.collection,
                entityId: change.id,
                operation: change.deleted ? 'delete' : 'upsert',
                payload: change.hash,
                attempts: Value(prior?.attempts ?? 0),
                lastError: Value(prior?.lastError),
                createdAt: prior?.createdAt ?? now,
                updatedAt: now,
              ),
            );
      }
    });
  }

  /// Server rows are keyed by uuid (D-018) while local ids are
  /// prefixed text (`note:...`, `tx:<fingerprint>`). The server
  /// id is a deterministic name-based uuid of collection+local
  /// id, so every device derives the same row for the same
  /// record with no mapping table; the original local id travels
  /// inside the encrypted payload.
  /// Step 8.6: the owner id is part of the derivation, so the
  /// same local record in two accounts does not produce the same
  /// server row id (no cross-account correlation for the server).
  /// Safe to change at the gate: no real rows exist yet.
  static String serverId(String userId, String collection, String localId) {
    final digest = crypto.sha256
        .convert(utf8.encode('locket.sync-id.v2|$userId|$collection|$localId'))
        .bytes;
    final bytes = digest.sublist(0, 16);
    bytes[6] = (bytes[6] & 0x0f) | 0x50; // version 5 style
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-'
        '${hex(10, 16)}';
  }

  /// L-21: a 401/403 from sync_records is not by itself proof
  /// this device was revoked -- grant, policy and quota errors
  /// (migration 4 raises sync_quota_exceeded, errcode 54000)
  /// can produce the same statuses, and treating them as
  /// revocation cleared the cached key and signed the owner
  /// out. Revocation is concluded only when this session's
  /// device row actually reads back revoked; otherwise the
  /// failure is a plain server error and the session survives.
  Future<AuthFailure> _failureForStatus(
    AuthSession session,
    int statusCode,
  ) async {
    if (statusCode == 401 || statusCode == 403) {
      if (await _devices.isCurrentRevoked(session)) {
        return AuthFailure.deviceRevoked;
      }
      return AuthFailure.unknown;
    }
    return AuthFailure.unknown;
  }

  // ------------------------------------------------------------------
  // Push

  Future<int> _push(
    AuthSession session,
    SyncDataKey dataKey,
    List<_Change> changes,
    int generation,
  ) async {
    var pushed = 0;
    var body = <Map<String, Object?>>[];
    var sent = <_Change>[];
    var bodyBytes = 0;
    final stampCap = _clock().add(const Duration(hours: 1));

    Future<void> flush() async {
      if (body.isEmpty) return;
      final batchBody = body;
      final batchSent = sent;
      body = <Map<String, Object?>>[];
      sent = <_Change>[];
      bodyBytes = 0;
      final response = await _auth.rest(
        'POST',
        '/rest/v1/sync_records?on_conflict=user_id,collection,id',
        session,
        body: batchBody,
        extraHeaders: const {
          'Prefer': 'resolution=merge-duplicates,return=minimal',
        },
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await _noteQueueFailure(batchSent);
        throw AuthException(
          await _failureForStatus(session, response.statusCode),
        );
      }
      await _db.transaction(() async {
        for (final change in batchSent) {
          await _writeShadow(
            change.collection,
            change.id,
            change.hash,
            change.version,
            change.updatedAt,
            change.deleted,
          );
          await (_db.delete(_db.syncOutbox)..where(
                (t) =>
                    t.entityType.equals(change.collection) &
                    t.entityId.equals(change.id),
              ))
              .go();
        }
      });
      pushed += batchSent.length;
    }

    for (final change in changes) {
      // R-097 M1: app lock (stop) halts the push between
      // records/batches instead of uploading the whole queue
      // after the PIN page is already showing.
      if (generation != _generation) break;
      // R-097 H3: explicit oversize handling. Estimate from the
      // plaintext first so a huge record is not re-encrypted on
      // every run; it stays queued, is counted in the status,
      // and its queue row says why. It never blocks the rest.
      final plainBytes = utf8.encode(jsonEncode(change.payload)).length;
      if (plainBytes > _maxCiphertextChars * 3 ~/ 4) {
        _runOversize++;
        await _db.customStatement(
          'UPDATE sync_outbox SET last_error = ? '
          'WHERE entity_type = ? AND entity_id = ?;',
          ['oversize_too_large', change.collection, change.id],
        );
        continue;
      }
      final sid = serverId(session.userId, change.collection, change.id);
      final version = change.version > 1000000000 ? 1000000000 : change.version;
      final stamp = change.updatedAt.isAfter(stampCap)
          ? stampCap
          : change.updatedAt;
      final ciphertext = await dataKey.encryptRecord(
        userId: session.userId,
        collection: change.collection,
        id: sid,
        version: version,
        plaintext: change.payload,
      );
      if (ciphertext.length > _maxCiphertextChars) {
        _runOversize++;
        await _db.customStatement(
          'UPDATE sync_outbox SET last_error = ? '
          'WHERE entity_type = ? AND entity_id = ?;',
          ['oversize_too_large', change.collection, change.id],
        );
        continue;
      }
      // R-097 H2: flush on byte budget (or row cap), whichever
      // comes first. A single record larger than the budget
      // still goes alone.
      if (sent.isNotEmpty &&
          (sent.length >= _batchSize ||
              bodyBytes + ciphertext.length > _pushByteBudget)) {
        await flush();
        if (generation != _generation) break;
      }
      sent.add(change);
      bodyBytes += ciphertext.length;
      body.add({
        'user_id': session.userId,
        'collection': change.collection,
        'id': sid,
        'ciphertext': ciphertext,
        'client_updated_at': stamp.toUtc().toIso8601String(),
        'deleted_at': change.deleted ? stamp.toUtc().toIso8601String() : null,
        'version': version,
      });
    }
    if (generation == _generation) await flush();
    if (_runOversize > 0) _setStatus(oversizeCount: _runOversize);
    return pushed;
  }

  Future<void> _noteQueueFailure(List<_Change> batch) async {
    for (final change in batch) {
      await _db.customStatement(
        'UPDATE sync_outbox SET attempts = attempts + 1, '
        'last_error = ? WHERE entity_type = ? AND entity_id = ?;',
        ['push_failed', change.collection, change.id],
      );
    }
  }

  // ------------------------------------------------------------------
  // Pull + apply

  /// Quarantined server record ids for [userId] (L-06): records
  /// whose payload could not be decrypted/validated. Their ids
  /// are kept locally so each pull retries exactly those rows
  /// (e.g. after the sending device re-pushes a fixed copy),
  /// instead of the watermark forgetting them forever.
  Future<List<String>> _quarantine(String userId) async {
    final raw = await _getMeta('sync.quarantine.$userId');
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        // R-097 M2: cap and sanitize on load too, not only on
        // save -- a crafted meta value must not make every pull
        // fire thousands of retry GETs.
        final seen = <String>{};
        return [
          for (final id in decoded)
            if (id is String &&
                id.length <= 64 &&
                RegExp(r'^[A-Za-z0-9-]+$').hasMatch(id) &&
                seen.add(id))
              id,
        ].take(200).toList();
      }
    } on FormatException {
      // Corrupt meta: start clean rather than wedge pull.
    }
    return [];
  }

  Future<void> _saveQuarantine(String userId, List<String> ids) async {
    // Bounded: a flood of corrupt records must not grow local
    // meta without limit. Oldest entries drop first.
    final kept = ids.length > 200 ? ids.sublist(ids.length - 200) : ids;
    await _setMeta('sync.quarantine.$userId', jsonEncode(kept));
  }

  Future<int> _pull(
    AuthSession session,
    SyncDataKey dataKey,
    int generation,
  ) async {
    final watermarkKey = 'sync.watermark.${session.userId}';
    var watermark = await _getMeta(watermarkKey);
    var applied = 0;
    var unreadable = 0;
    final quarantine = await _quarantine(session.userId);
    var quarantineDirty = false;

    Future<void> persistProgress() async {
      if (watermark != null) await _setMeta(watermarkKey, watermark);
      if (quarantineDirty) {
        await _saveQuarantine(session.userId, quarantine);
        quarantineDirty = false;
      }
    }

    // L-06: retry quarantined records first. One that now
    // applies (or is gone / superseded) leaves the list; one
    // that is still unreadable stays for the next pull; a
    // transient failure aborts the pull for backoff, exactly
    // like a transient failure in the main loop below.
    // R-097 M2: at most 20 quarantine retries per pull, rotating
    // failures to the back so one poison record cannot starve
    // the rest or turn every pull into 200 sequential GETs.
    for (final id in quarantine.take(20).toList()) {
      if (generation != _generation) {
        await persistProgress();
        return applied;
      }
      final response = await _auth.rest(
        'GET',
        '/rest/v1/sync_records?select=collection,id,ciphertext,'
            'client_updated_at,deleted_at,version,server_updated_at'
            '&id=eq.${Uri.encodeComponent(id)}',
        session,
      );
      if (response.statusCode != 200) {
        throw AuthException(
          await _failureForStatus(session, response.statusCode),
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty || decoded.first is! Map) {
        quarantine.remove(id);
        quarantineDirty = true;
        continue;
      }
      try {
        if (await _applyRemote(session, dataKey, decoded.first as Map)) {
          applied++;
        }
        quarantine.remove(id);
        quarantineDirty = true;
      } on SyncCryptoException {
        unreadable++;
        quarantine.remove(id);
        quarantine.add(id);
        quarantineDirty = true;
      } on FormatException {
        unreadable++;
        quarantine.remove(id);
        quarantine.add(id);
        quarantineDirty = true;
      } on _UnsupportedRecord {
        unreadable++;
        quarantine.remove(id);
        quarantine.add(id);
        quarantineDirty = true;
      }
    }

    var parsedWatermark = watermark == null
        ? null
        : DateTime.tryParse(watermark)?.toUtc();
    if (parsedWatermark != null &&
        parsedWatermark.isAfter(_clock().add(const Duration(days: 1)))) {
      // Malformed/future watermark must not wedge pull forever.
      parsedWatermark = null;
      watermark = null;
    }
    // Two-second overlap behind the watermark, so a record
    // committed late with a stamp at/just before it is re-read
    // (apply is idempotent via the shadow hash).
    final since = parsedWatermark
        ?.subtract(const Duration(seconds: 2))
        .toUtc()
        .toIso8601String();

    // L-22 keyset paging on (server_updated_at, id) instead of
    // offset: if a row already seen is updated mid-pull it
    // moves to the end, offset paging then shifts and silently
    // skips an unseen row, and the watermark passes it. A
    // keyset cursor only ever advances over rows actually
    // returned, in order, so unseen rows cannot be skipped and
    // more than a page of equal timestamps still pages through
    // by id.
    String? cursorStamp;
    String? cursorId;
    var pageSize = pullPageSize;
    while (true) {
      if (generation != _generation) {
        await persistProgress();
        _runUnreadable += unreadable;
        _setStatus(unreadableCount: _runUnreadable);
        return applied;
      }
      final String filter;
      if (cursorStamp != null && cursorId != null) {
        final or =
            '(server_updated_at.gt."$cursorStamp",'
            'and(server_updated_at.eq."$cursorStamp",id.gt."$cursorId"))';
        filter = '&or=${Uri.encodeComponent(or)}';
      } else if (since != null) {
        filter = '&server_updated_at=gte.${Uri.encodeComponent(since)}';
      } else {
        filter = '';
      }
      final requestedSize = pageSize;
      final response = await _auth.rest(
        'GET',
        '/rest/v1/sync_records?select=collection,id,ciphertext,'
            'client_updated_at,deleted_at,version,server_updated_at'
            '&order=server_updated_at.asc,id.asc'
            '&limit=$requestedSize$filter',
        session,
      );
      if (response.statusCode != 200) {
        await persistProgress();
        throw AuthException(
          await _failureForStatus(session, response.statusCode),
        );
      }
      // R-097 H2: adapt the next page to the byte budget.
      if (response.body.length > _pullByteBudget && pageSize > 10) {
        pageSize = pageSize ~/ 2 < 10 ? 10 : pageSize ~/ 2;
      } else if (response.body.length < 256 * 1024 && pageSize < pullPageSize) {
        pageSize = pageSize * 2 > pullPageSize ? pullPageSize : pageSize * 2;
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) break;
      for (final raw in decoded) {
        if (raw is! Map) {
          unreadable++;
          continue;
        }
        try {
          if (await _applyRemote(session, dataKey, raw)) applied++;
        } on _UnsupportedRecord {
          // Written by a newer app: stop without advancing the
          // watermark past it, so an upgrade re-pulls it
          // (phase-8 audit).
          unreadable++;
          await persistProgress();
          _runUnreadable += unreadable;
          _setStatus(unreadableCount: _runUnreadable);
          return applied;
        } on SyncCryptoException {
          // L-06 quarantine: a corrupt/tampered record is
          // skipped and remembered for retry; it must never
          // wedge every later record behind it.
          unreadable++;
          final id = raw['id'];
          if (id is String && !quarantine.contains(id)) {
            quarantine.add(id);
            quarantineDirty = true;
          }
        } on FormatException {
          unreadable++;
          final id = raw['id'];
          if (id is String && !quarantine.contains(id)) {
            quarantine.add(id);
            quarantineDirty = true;
          }
        } catch (_) {
          // L-06: anything else (database closing on lock, disk
          // full, a unique conflict) is transient until proven
          // otherwise. The watermark stays before this record
          // (only earlier records were folded into it, and the
          // overlap window re-reads them idempotently) and the
          // error propagates so the run backs off and retries,
          // instead of the record being skipped forever and the
          // devices silently diverging.
          try {
            await persistProgress();
          } catch (_) {
            // The same failure may block the meta write; the
            // next pull then simply re-reads from the older
            // watermark, which is still correct.
          }
          _runUnreadable += unreadable;
          _setStatus(unreadableCount: _runUnreadable);
          rethrow;
        }
        final stamp = raw['server_updated_at'];
        if (stamp is String &&
            (watermark == null || stamp.compareTo(watermark) > 0)) {
          watermark = stamp;
        }
      }
      // A full page at the size just requested means more may
      // follow; pageSize may have shrunk for the NEXT request,
      // so compare against the rows actually returned vs the
      // cursor advance below, not the new size.
      if (decoded.length < requestedSize) break;
      final last = decoded.last;
      final lastStamp = last is Map ? last['server_updated_at'] : null;
      final lastId = last is Map ? last['id'] : null;
      if (lastStamp is! String || lastId is! String) break;
      if (lastStamp == cursorStamp && lastId == cursorId) break;
      cursorStamp = lastStamp;
      cursorId = lastId;
      // Persist per page: a crash mid-pull resumes near here,
      // and the overlap makes re-reading the seam harmless.
      await persistProgress();
    }
    await persistProgress();
    _runUnreadable += unreadable;
    _setStatus(unreadableCount: _runUnreadable);
    return applied;
  }

  /// Apply one remote record if it wins the conflict rule.
  /// Returns true when local data changed.
  Future<bool> _applyRemote(
    AuthSession session,
    SyncDataKey dataKey,
    Map<dynamic, dynamic> record,
  ) async {
    final collection = record['collection'];
    final id = record['id'];
    final ciphertext = record['ciphertext'];
    final version = record['version'];
    final stampText = record['client_updated_at'];
    if (collection is String && !syncCollections.contains(collection)) {
      // A collection from a newer app: ignore (forward compat),
      // never quarantine-loop on it.
      return false;
    }
    if (collection is! String ||
        id is! String ||
        ciphertext is! String ||
        version is! int ||
        stampText is! String) {
      // R-097 H4: malformed records quarantine (bounded retry)
      // instead of being silently forgotten past the watermark.
      throw const FormatException('remote record shape');
    }
    if (ciphertext.length > _maxCiphertextChars) {
      throw const FormatException('remote record oversize');
    }
    if (version < 1 || version > 1000000000) {
      throw const FormatException('remote record version');
    }
    final payload = await dataKey.decryptRecord(
      userId: session.userId,
      collection: collection,
      id: id,
      version: version,
      envelope: ciphertext,
    );
    final payloadSchema = payload['schema'];
    if (payloadSchema is int && payloadSchema > _db.schemaVersion) {
      // Written by a newer app: quarantine without advancing the
      // watermark past it, so an upgrade re-pulls it instead of
      // the record being forgotten (phase-8 audit).
      throw const _UnsupportedRecord();
    }
    final rowMap = payload['row'];
    // Step 8.6: edit stamp and deletion come from inside the
    // encrypted payload, never from the plaintext columns a
    // server operator could flip. The column stamp is only a
    // fallback for tombstones. Stamps are clamped to a plausible
    // window so a future-dated record cannot poison
    // last-writer-wins forever.
    var remoteStamp = rowMap is Map
        ? _rowStamp(rowMap.cast<String, Object?>())
        : DateTime.tryParse(stampText)?.toUtc();
    if (remoteStamp == null) {
      throw const FormatException('remote record stamp');
    }
    final serverStamp = DateTime.tryParse('${record['server_updated_at']}')
        ?.toUtc();
    final cap = (serverStamp ?? _clock()).add(const Duration(days: 1));
    if (remoteStamp.isAfter(cap)) remoteStamp = cap;
    if (remoteStamp.isBefore(DateTime.utc(2020))) {
      remoteStamp = DateTime.utc(2020);
    }
    final stamp = remoteStamp;
    final remoteDeleted =
        payload['tombstone'] == true ||
        (rowMap is Map && rowMap['deleted_at'] != null);
    // The local id travels inside the encrypted payload (server
    // rows are keyed by derived uuid, see serverId).
    final localId = rowMap is Map ? rowMap['id'] : payload['id'];
    if (localId is! String || localId.isEmpty || localId.length > 512) {
      throw const FormatException('remote record id');
    }
    if (serverId(session.userId, collection, localId) != id) {
      throw const FormatException('remote record id mismatch');
    }
    // L-20: device-local settings never apply from another
    // device. Rows an older build already uploaded stay on the
    // server untouched; they are simply ignored here.
    if (_isLocalOnlySetting(
      collection,
      localId,
      rowMap is Map ? rowMap.cast<String, Object?>() : null,
    )) {
      return false;
    }
    final remoteHash = rowMap is Map
        ? _payloadHash(
            _stripDerived(collection, rowMap.cast<String, Object?>()),
          )
        : _payloadHash(payload);

    // Point query by composite PK; loading the whole shadow
    // table per pulled record made first sync O(n^2) (10.2).
    final shadowRow =
        await (_db.select(_db.syncShadow)..where(
              (t) =>
                  t.collection.equals(collection) & t.entityId.equals(localId),
            ))
            .getSingleOrNull();
    final shadow = shadowRow == null
        ? null
        : _Shadow(
            shadowRow.payloadHash,
            shadowRow.version,
            shadowRow.clientUpdatedAt.toUtc(),
            shadowRow.deleted,
          );
    if (shadow != null &&
        shadow.hash == remoteHash &&
        shadow.version >= version) {
      return false; // Our own echo or already applied.
    }

    final local = await _localRow(collection, localId);
    final localStamp = local != null ? _rowStamp(local) : shadow?.updatedAt;
    final localVersion = shadow?.version ?? 0;
    final localDeleted = local == null
        ? (shadow?.deleted ?? false)
        : local['deleted_at'] != null;
    final localHash = local == null ? null : _payloadHash(local);

    final remoteWins = _remoteWins(
      remoteStamp: stamp,
      remoteVersion: version,
      remoteDeleted: remoteDeleted,
      remoteHash: remoteHash,
      localStamp: localStamp,
      localVersion: localVersion,
      localDeleted: localDeleted,
      localHash: localHash,
    );
    if (!remoteWins) {
      // Local state wins but the server holds a different
      // (older/rolled-back/overwritten) record: invalidate the
      // shadow hash so the next scan re-pushes local state at a
      // higher version. Without this the divergence is permanent
      // -- e.g. two devices push concurrently and the older push
      // lands last (phase-8 audit).
      if (shadow != null && shadow.hash != remoteHash) {
        _repairQueued = true;
        await _writeShadow(
          collection,
          localId,
          '',
          version > shadow.version ? version : shadow.version,
          shadow.updatedAt,
          // A winning local tombstone must re-push as a tombstone
          // change, which the scan only emits for non-deleted
          // shadows.
          local == null ? false : shadow.deleted,
        );
      }
      return false;
    }

    var appliedNow = false;
    await _db.transaction(() async {
      // Re-check inside the transaction: a local edit made while
      // pulling must not be overwritten by the older remote row.
      final current = await _localRow(collection, localId);
      final currentHash = current == null ? null : _payloadHash(current);
      if (currentHash != localHash) return;
      appliedNow = true;
      if (payload['tombstone'] == true || rowMap is! Map) {
        // R-097 M23: senders/accounts soft-delete so the owner's
        // approval decision and card settings survive a remote
        // tombstone (a hard delete resurrected the sender as
        // pending on the next SMS and lost card settings).
        if ((collection == 'sms_senders' || collection == 'bank_accounts') &&
            current != null) {
          final stampSeconds = stamp.millisecondsSinceEpoch ~/ 1000;
          await _db.customStatement(
            'UPDATE "$collection" SET deleted_at = ?, '
            'updated_at = ? WHERE id = ?;',
            [stampSeconds, stampSeconds, localId],
          );
        } else {
          await _db.customStatement('DELETE FROM "$collection" WHERE id = ?;', [
            localId,
          ]);
        }
      } else {
        // Store the clamped stamp, not a future-dated one, or
        // this device would keep losing to it locally (8.6).
        final row = rowMap.cast<String, Object?>();
        final capSeconds = stamp.millisecondsSinceEpoch ~/ 1000;
        for (final col in ['updated_at', 'deleted_at']) {
          final v = row[col];
          if (v is int && v > capSeconds) row[col] = capSeconds;
        }
        await _upsertRow(collection, row);
      }
      // Shadow hash of what was actually stored (known columns,
      // clamped stamps): unknown columns from a newer device
      // must not make this device re-push a downgraded row.
      final stored = await _localRow(collection, localId);
      await _writeShadow(
        collection,
        localId,
        stored == null ? remoteHash : _payloadHash(stored),
        version,
        stamp,
        remoteDeleted,
      );
      await (_db.delete(_db.syncOutbox)..where(
            (t) => t.entityType.equals(collection) & t.entityId.equals(localId),
          ))
          .go();
    });
    return appliedNow;
  }

  static bool _remoteWins({
    required DateTime remoteStamp,
    required int remoteVersion,
    required bool remoteDeleted,
    required String remoteHash,
    required DateTime? localStamp,
    required int localVersion,
    required bool localDeleted,
    required String? localHash,
  }) {
    if (localStamp == null) return true;
    final byStamp = remoteStamp.compareTo(localStamp);
    if (byStamp != 0) return byStamp > 0;
    if (remoteVersion != localVersion) return remoteVersion > localVersion;
    if (remoteDeleted != localDeleted) return remoteDeleted;
    if (localHash == null) return true;
    return remoteHash.compareTo(localHash) > 0;
  }

  Future<Map<String, Object?>?> _localRow(String collection, String id) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM "$collection" WHERE id = ?;',
          variables: [Variable<String>(id)],
        )
        .get();
    if (rows.isEmpty) return null;
    return _stripDerived(collection, {
      for (final entry in rows.first.data.entries)
        entry.key: _encodeCell(entry.value),
    });
  }

  Future<void> _upsertRow(String collection, Map<String, Object?> row) async {
    await _tableColumns();
    final types = _typesCache![collection]!;
    final notNull = _notNullCache![collection]!;
    row = _stripDerived(collection, row);
    // Only columns this schema knows: a newer device may send
    // columns this build predates; they are ignored, not fatal.
    final columns = row.keys.where(types.containsKey).toList();
    if (!columns.contains('id') || columns.length < 2) {
      throw const FormatException('remote row shape');
    }
    // Step 8.6 payload validation: a validly encrypted but
    // malformed row (wrong types, nested maps, NULL in a NOT
    // NULL column) must be quarantined by the caller, never
    // written into SQLite where typed reads would crash later.
    for (final col in columns) {
      final value = row[col];
      if (value == null) {
        if (notNull.contains(col)) {
          throw const FormatException('remote row null');
        }
        continue;
      }
      final type = (types[col] ?? '').toUpperCase();
      final ok = switch (type) {
        'INTEGER' || 'INT' || 'BIGINT' => value is int || value is bool,
        'REAL' || 'DOUBLE' || 'FLOAT' => value is num,
        'BLOB' => value is Map && value['\$blob'] is String,
        _ => value is String || value is int,
      };
      if (!ok) throw const FormatException('remote row type');
      if (value is String && value.length > 200000) {
        throw const FormatException('remote row size');
      }
      if (value is int && value.abs() > 9000000000000000) {
        throw const FormatException('remote row number range');
      }
      if (value is Map && (value[r'$blob'] as String).length > 200000) {
        throw const FormatException('remote row blob size');
      }
      // R-097 H4: enum columns must carry known values; an
      // unknown status/kind/direction from a crafted record
      // used to land in SQLite and break typed reads later.
      final allowed = _remoteEnumValues[collection]?[col];
      if (allowed != null && value is String && !allowed.contains(value)) {
        throw const FormatException('remote row enum');
      }
    }
    final assignments = columns
        .where((c) => c != 'id')
        .map((c) => '"$c" = excluded."$c"')
        .join(', ');
    final sql =
        'INSERT INTO "$collection" '
        '(${columns.map((c) => '"$c"').join(', ')}) '
        'VALUES (${List.filled(columns.length, '?').join(', ')}) '
        'ON CONFLICT(id) DO UPDATE SET $assignments;';
    try {
      await _db.customStatement(sql, [
        for (final col in columns) _decodeCell(row[col]),
      ]);
    } catch (e) {
      // R-097 H4: a unique-key conflict (setting_key, sender_id,
      // fingerprint, ...) is a crafted/corrupt record, not a
      // transient failure: quarantine it instead of wedging
      // every pull behind it forever. Legitimate rows use
      // deterministic ids, so their unique keys never collide
      // under a different id.
      if ('$e'.contains('UNIQUE constraint')) {
        throw const FormatException('remote row unique conflict');
      }
      rethrow;
    }
  }

  /// Known enum values per collection/column (R-097 H4).
  static const _remoteEnumValues = <String, Map<String, Set<String>>>{
    'sms_senders': {
      'status': {'pending', 'approved', 'rejected'},
    },
    'bank_transactions': {
      'direction': {'credit', 'debit'},
      'source': {'sms', 'manual', 'adjustment', 'import'},
      'status': {'recorded', 'pending', 'ignored', 'rejected'},
    },
    'tx_categories': {
      'kind': {'income', 'expense', 'neutral'},
    },
    'balance_discrepancies': {
      'status': {'open', 'reviewed', 'rejected', 'adjusted', 'resolved'},
      'kind': {'gap', 'duplicate'},
    },
    'notes': {
      'kind': {'text', 'checklist'},
    },
    'reminders': {
      'kind': {
        'birthday',
        'appointment',
        'anniversary',
        'memorial',
        'bill',
        'rent',
        'expiry',
        'subscription',
        'medication',
        'carService',
        'travel',
        'followUp',
        'custom',
      },
      'repeat': {'none', 'daily', 'weekly', 'monthly', 'yearly'},
      'status': {'active', 'done'},
    },
    'obligations': {
      'kind': {'debt', 'installment', 'check'},
      'direction': {'owe', 'owed'},
      'manual_status': {'bounced', 'returned'},
    },
    'obligation_payments': {
      'settle_kind': {'cash', 'bank'},
    },
    'vault_items': {
      'kind': {'password', 'token', 'totp'},
      'totp_algorithm': {'sha1', 'sha256', 'sha512'},
    },
  };

  Future<void> _writeShadow(
    String collection,
    String id,
    String hash,
    int version,
    DateTime updatedAt,
    bool deleted,
  ) async {
    await _db
        .into(_db.syncShadow)
        .insertOnConflictUpdate(
          SyncShadowCompanion.insert(
            collection: collection,
            entityId: id,
            payloadHash: hash,
            version: Value(version),
            clientUpdatedAt: updatedAt.toUtc(),
            deleted: Value(deleted),
          ),
        );
  }

  // ------------------------------------------------------------------
  // Encoding helpers

  /// JSON-safe cell encoding, same shape as encrypted backups:
  /// blobs tagged, drift DateTime/bool already ints in SQLite.
  static Object? _encodeCell(Object? value) {
    if (value is List<int>) return {'\$blob': base64Encode(value)};
    return value;
  }

  static Object? _decodeCell(Object? value) {
    if (value is Map && value['\$blob'] is String) {
      return base64Decode(value['\$blob'] as String);
    }
    if (value is bool) return value ? 1 : 0;
    return value;
  }

  /// Canonical hash: sorted keys, so sender and receiver agree
  /// regardless of column order.
  static String _payloadHash(Map<String, Object?> map) {
    Object? canonical(Object? value) {
      if (value is Map) {
        final keys = value.keys.map((k) => '$k').toList()..sort();
        return {for (final k in keys) k: canonical(value[k])};
      }
      if (value is List) return [for (final v in value) canonical(v)];
      return value;
    }

    return crypto.sha256
        .convert(utf8.encode(jsonEncode(canonical(map))))
        .toString();
  }

  /// Row edit stamp: drift stores DateTime as unix seconds.
  static DateTime _rowStamp(Map<String, Object?> row) {
    final raw = row['updated_at'];
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
    }
    if (raw is String) {
      return DateTime.tryParse(raw)?.toUtc() ?? DateTime.utc(2020);
    }
    return DateTime.utc(2020);
  }

  Future<String?> _getMeta(String key) async {
    final row = await (_db.select(
      _db.appMeta,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _setMeta(String key, String value) async {
    await _db
        .into(_db.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(key: key, value: value, updatedAt: _clock()),
        );
  }
}
