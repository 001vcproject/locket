import 'dart:async';

import 'package:flutter/services.dart'
    show
        HapticFeedback,
        HardwareKeyboard,
        KeyDownEvent,
        KeyRepeatEvent,
        LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/biometric.dart';
import '../core/db/database.dart';
import '../core/money.dart';
import '../core/settings.dart';
import '../core/settings_store.dart';
import '../core/secure_window.dart';
import '../design/components.dart' show SadafPressable, SadafSegmented;
import '../design/entry.dart';
import '../design/surfaces.dart' show SadafKeypad, SadafPinDots, showSadafSheet;
import '../design/tokens.dart';
import 'accounting/reconciliation.dart';
import 'accounting/sender_approval.dart';
import 'accounting/sms_import.dart';
import 'account/auth_service.dart';
import 'account/sync_key_service.dart';
import 'accounting/sms_inbox.dart';
import 'onboarding/onboarding_page.dart';
import 'onboarding/permissions.dart';
import 'shell.dart';

/// Real PIN setup and unlock (R-019, step 4.2). First run chooses a
/// 4- or 6-digit PIN and confirms it; the random device key is
/// wrapped by that PIN and kept in platform secure storage
/// (see core/app_lock.dart). Later runs unlock by unwrapping the
/// device key and opening the encrypted database with it. Wrong PINs
/// shake the dots and lock the pad with a persisted backoff.
/// Fingerprint (step 4.3) appears in the empty keypad slot beside 0
/// only when enabled and enrolled; tapping it (or first showing the
/// page) reads the biometric-bound slot, which shows the system
/// prompt. PIN always remains available.
/// Maps a physical-keyboard key label to a PIN digit. Persian and
/// Arabic-Indic digits count too: on a Persian Windows keyboard the
/// digit row reports «۱»..«۹», and only Latin labels were accepted,
/// so keyboard entry silently did nothing (audit).
String? pinDigitForKeyLabel(String label) {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  if (label.length != 1) return null;
  if ('0123456789'.contains(label)) return label;
  final p = persian.indexOf(label);
  if (p >= 0) return '$p';
  final a = arabic.indexOf(label);
  if (a >= 0) return '$a';
  return null;
}

final _numpadDigits = {
  LogicalKeyboardKey.numpad0: '0',
  LogicalKeyboardKey.numpad1: '1',
  LogicalKeyboardKey.numpad2: '2',
  LogicalKeyboardKey.numpad3: '3',
  LogicalKeyboardKey.numpad4: '4',
  LogicalKeyboardKey.numpad5: '5',
  LogicalKeyboardKey.numpad6: '6',
  LogicalKeyboardKey.numpad7: '7',
  LogicalKeyboardKey.numpad8: '8',
  LogicalKeyboardKey.numpad9: '9',
};

typedef DatabaseOpener = Future<LocketDatabase> Function(String passphrase);

enum _LockMode { loading, setup, confirm, unlock, failed }

class PinLockPage extends StatefulWidget {
  const PinLockPage({
    super.key,
    this.lockService,
    this.openDatabase,
    this.onboardingGate = true,
    this.permissions,
    this.authService,
  });

  /// Injectable for tests; production uses platform secure storage.
  final AppLockService? lockService;

  /// Injectable for tests; production opens the encrypted file DB.
  final DatabaseOpener? openDatabase;

  /// Mandatory onboarding gate after unlock (R-072).
  final bool onboardingGate;

  /// Injectable for onboarding tests.
  final PermissionsPlatform? permissions;
  final AuthService? authService;

  @override
  State<PinLockPage> createState() => _PinLockPageState();
}

class _PinLockPageState extends State<PinLockPage> {
  late final AppLockService _lock =
      widget.lockService ?? AppLockService.platform();
  late final DatabaseOpener _openDatabase =
      widget.openDatabase ?? openLocketDatabase;

  _LockMode _mode = _LockMode.loading;
  int _pinLength = 4;
  String _pin = '';
  String _firstPin = '';
  String? _error;
  bool _pinError = false;
  bool _busy = false;
  bool _biometricReady = false;
  bool _biometricTried = false;
  DateTime? _lockedUntil;
  Timer? _countdown;

  bool get _lockedOut =>
      _lockedUntil != null && _lockedUntil!.isAfter(DateTime.now());
  bool get _padEnabled => !_busy && !_lockedOut && _mode != _LockMode.loading;

  @override
  void initState() {
    super.initState();
    // No screenshots / recents preview of the PIN page
    // (design system 12, audit).
    SecureWindow.acquire();
    _load();
  }

  @override
  void dispose() {
    _countdown?.cancel();
    SecureWindow.release();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final state = await _lock.state();
      if (!mounted) return;
      setState(() {
        switch (state) {
          case AppLockNotSetup():
            _mode = _LockMode.setup;
          case AppLockLocked(:final pinLength, :final lockedUntil):
            _mode = _LockMode.unlock;
            _pinLength = pinLength;
            _lockedUntil = lockedUntil;
        }
      });
      _armCountdown();
      await _checkBiometric();
    } catch (_) {
      // Fail closed: without secure storage there is no safe way in,
      // and no plaintext fallback is offered.
      if (mounted) setState(() => _mode = _LockMode.failed);
    }
  }

  Future<void> _checkBiometric() async {
    if (_mode != _LockMode.unlock) return;
    try {
      final enabled = await _lock.biometricEnabled();
      final availability = await _lock.biometricAvailability();
      if (!mounted) return;
      setState(
        () => _biometricReady =
            enabled && availability == BiometricAvailability.available,
      );
      // iOS-like: offer the finger immediately, once. Cancelling
      // leaves the PIN pad; the button retries.
      if (_biometricReady && !_biometricTried) {
        _biometricTried = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _biometricUnlock();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _biometricReady = false);
    }
  }

  Future<void> _biometricUnlock() async {
    if (_busy || _mode != _LockMode.unlock) return;
    await _finish(() => _lock.unlockWithBiometric());
  }

  void _armCountdown() {
    _countdown?.cancel();
    if (!_lockedOut) return;
    _countdown = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_lockedOut) _countdown?.cancel();
    });
  }

  void _press(String digit) {
    if (!_padEnabled || _pin.length >= _pinLength) return;
    setState(() {
      _pin += digit;
      _error = null;
      _pinError = false;
    });
    if (_pin.length == _pinLength) _submit();
  }

  void _backspace() {
    if (!_padEnabled || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    final entered = _pin;
    switch (_mode) {
      case _LockMode.setup:
        setState(() {
          _firstPin = entered;
          _pin = '';
          _mode = _LockMode.confirm;
        });
      case _LockMode.confirm:
        if (entered != _firstPin) {
          _reject('دو رمز یکسان نیستند، از اول تلاش کنید');
          setState(() {
            _firstPin = '';
            _mode = _LockMode.setup;
          });
          return;
        }
        await _finish(() => _lock.setupPin(entered));
      case _LockMode.unlock:
        await _finish(() => _lock.unlock(entered));
      case _LockMode.loading:
      case _LockMode.failed:
        break;
    }
  }

  /// Runs setup/unlock, opens the encrypted database with the device
  /// key (proving the key works), then enters the shell.
  Future<void> _finish(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final passphrase = await action();
      final database = await _openDatabase(passphrase);
      await database.schemaVersionQuery();
      // Persisted settings load before the shell shows (step 4.5).
      await SettingsPersistence.attach(database);
      // Step 5.2: drain the encrypted background SMS inbox now that
      // the database is open; items queue for sender review (5.3).
      // Best effort: SMS plumbing must never block unlocking.
      // Not awaited: unlocking must never wait on SMS plumbing.
      unawaited(() async {
        try {
          // R-094 one-time update sweep: a pending sender that is
          // the same bank as an approved one resolves (held items
          // convert, no duplicates) even before any new SMS or
          // import; the service guards it with an appMeta flag so
          // it runs exactly once. Before syncReceiverPrefs so the
          // native notify list includes auto-approved senders.
          await SenderApprovalService(database)
              .resolvePendingSameBankSendersOnce();
          final platform = SmsPlatform();
          await syncReceiverPrefs(database, platform: platform);
          final drained = await platform.drainInbox();
          if (drained.isNotEmpty) {
            final drainResult = await SmsInboxProcessor(database)
                .process(drained);
            // Audit M9: delete native files only after processing
            // succeeded; a crash before this redelivers safely.
            // R-097 M22: failed entries stay for retry (dropped
            // poison entries ack like successes).
            await platform.ackInbox([
              for (final sms in drained)
                if (sms.inboxId != null &&
                    !drainResult.failedInboxIds.contains(sms.inboxId))
                  sms.inboxId!,
            ]);
          }
          // Catch-up scan (R-043): anything the background
          // receiver missed while the app was killed is picked up
          // from the inbox; fingerprint dedupe keeps it once-only.
          if (smsTrackingSetting.value && await platform.hasPermission()) {
            await catchUpSms(database, PlatformSmsInboxProvider(platform));
            // R-084 one-time repair on update: re-scan the window
            // with the smarter parser so previously unknown-bank
            // (Blu) messages merge/relabel with no duplicates,
            // then recompute every balance from the latest
            // bank-reported figure. Fingerprint dedupe makes the
            // scan itself a no-op for already-known messages.
            const repairKey = 'repair_v113_unknown_bank';
            final repaired = await (database.select(
              database.appMeta,
            )..where((t) => t.key.equals(repairKey))).getSingleOrNull();
            if (repaired == null) {
              await SmsImportService(
                database,
                PlatformSmsInboxProvider(platform),
              ).run();
              await ReconciliationService(database)
                  .reconcileAll(fullHistory: true);
              final now = DateTime.now().toUtc();
              await database
                  .into(database.appMeta)
                  .insertOnConflictUpdate(
                    AppMetaCompanion.insert(
                      key: repairKey,
                      value: 'done',
                      updatedAt: now,
                    ),
                  );
            }
            await syncReceiverPrefs(database, platform: platform);
          }
        } catch (e) {
          // Retried on the next unlock; inbox files stay encrypted.
          // Audit L-30: record the failure kind (no message data).
          debugPrint('sms drain deferred: ${e.runtimeType}');
        }
      }());
      if (!mounted) return;
      // Onboarding gate (R-072): permissions, account and SMS
      // discovery come before the tabs. Existing installs with
      // a PIN but no account go through it too; local data is
      // never wiped. Once finished (flag in the encrypted DB)
      // and signed in with encryption ready, unlock goes
      // straight to the shell.
      final startStep = await _onboardingStartStep(database);
      if (!mounted) return;
      void enterShell() {
        // Locket opens motion (MOTION.md row 1) over Home.
        HapticFeedback.mediumImpact();
        Navigator.of(context).pushAndRemoveUntil(
          SadafLocketOpensRoute(
            builder: (_) => LocketShell(database: database, lockService: _lock),
          ),
          (route) => false,
        );
      }

      // Nothing may stay under the shell either (phase-7 audit):
      // a stale route below would resurface on system back.
      if (startStep == null) {
        enterShell();
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          SadafLocketOpensRoute(
            builder: (_) => OnboardingPage(
              database: database,
              startStep: startStep,
              permissions: widget.permissions,
              authService: widget.authService,
              onDone: enterShell,
            ),
          ),
          (route) => false,
        );
      }
    } on BiometricCancelledException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'اثر انگشت لغو شد، رمز را وارد کنید';
      });
    } on BiometricFailedException {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _busy = false;
        _error = 'اثر انگشت شناخته نشد، دوباره تلاش کنید';
      });
    } on BiometricUnavailableException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _biometricReady = false;
        _error = 'اثر انگشت در دسترس نیست، رمز را وارد کنید';
      });
    } on WrongPinException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lockedUntil = DateTime.now().add(e.lockout);
      });
      _reject('رمز نادرست است');
      _armCountdown();
    } on PinLockoutException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lockedUntil = DateTime.now().add(e.remaining);
        _pin = '';
      });
      _armCountdown();
      await _checkBiometric();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _pin = '';
        _error = 'باز کردن قفل انجام نشد، دوباره تلاش کنید';
      });
      // If setup already wrote the PIN record but opening the
      // database failed, staying in setup mode would loop forever
      // (setup refuses to overwrite); reload so the page switches
      // to unlock (phase-4 audit).
      if (_mode == _LockMode.confirm) await _load();
    }
  }

  /// Null when onboarding is complete; otherwise the step to
  /// start from. Any doubt (offline key check, unreadable flag)
  /// keeps the owner in the gate flow only when there is no
  /// session at all; a signed-in owner with a cached key is
  /// never trapped by a network hiccup.
  Future<int?> _onboardingStartStep(LocketDatabase database) async {
    if (!widget.onboardingGate) return null;
    try {
      final auth = widget.authService ?? AuthService();
      final session = await auth.restoreSession();
      final done = await onboardingDone(database);
      if (session == null) {
        final status = await (widget.permissions ?? MethodChannelPermissions())
            .status();
        return status.requiredGranted && status.exactAlarm ? 1 : 0;
      }
      final keys = SyncKeyService(auth: auth, database: database);
      final cached = await keys.cachedKey(session.userId);
      if (cached != null && done) return null;
      if (cached != null && !done) {
        // Account + encryption ready but SMS discovery never
        // ran (upgraded install): permissions, then discovery.
        final status = await (widget.permissions ?? MethodChannelPermissions())
            .status();
        return status.supported && !status.sms ? 0 : 2;
      }
      // Signed in but encryption not ready on this device.
      return 1;
    } catch (_) {
      // Never trap the owner behind a broken check when a
      // session may exist; the account page remains reachable
      // from More and the gate retries next unlock if the
      // flag is still unset and no session is stored.
      return null;
    }
  }

  void _reject(String message) {
    HapticFeedback.heavyImpact();
    setState(() {
      _pin = '';
      _error = message;
      _pinError = true;
    });
  }

  String get _title => switch (_mode) {
    _LockMode.setup => 'رمز ورود بسازید',
    _LockMode.confirm => 'رمز را دوباره وارد کنید',
    _LockMode.unlock => 'رمز ورود را وارد کنید',
    _LockMode.loading => 'در حال آماده‌سازی',
    _LockMode.failed => 'ذخیره‌سازی امن در دسترس نیست',
  };

  String get _subtitle => switch (_mode) {
    _LockMode.setup => 'برای ورود به لاکت روی این دستگاه',
    _LockMode.confirm => 'برای اطمینان از درست بودن رمز',
    _LockMode.unlock => '',
    _LockMode.loading => '',
    _LockMode.failed => 'برنامه را ببندید و دوباره باز کنید',
  };

  @override
  Widget build(BuildContext context) {
    // Physical keyboard entry (Windows): digits and Backspace work
    // without touching the pad. System back never leaves the PIN
    // page (phase-7 audit): back must not become a way around.
    return PopScope(
      canPop: false,
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          final keys = HardwareKeyboard.instance;
          if (keys.isControlPressed ||
              keys.isAltPressed ||
              keys.isMetaPressed) {
            return KeyEventResult.ignored;
          }
          if (event is KeyRepeatEvent &&
              (event.logicalKey == LogicalKeyboardKey.backspace ||
                  event.logicalKey == LogicalKeyboardKey.delete)) {
            _backspace();
            return KeyEventResult.handled;
          }
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final digit =
              _numpadDigits[event.logicalKey] ??
              pinDigitForKeyLabel(event.logicalKey.keyLabel);
          if (digit != null) {
            _press(digit);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.backspace ||
              event.logicalKey == LogicalKeyboardKey.delete) {
            _backspace();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SadafAmbient(
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Compact on short screens so the keypad stays
                  // reachable (320x568, 200% text).
                  final compact = constraints.maxHeight < 680;
                  final emblem = compact ? 84.0 : SadafSize.emblem;
                  final showPad =
                      _mode != _LockMode.loading && _mode != _LockMode.failed;
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: SadafSpace.s6,
                          vertical: SadafSpace.s6,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SadafEmblem(size: emblem),
                            SizedBox(
                              height: compact ? SadafSpace.s3 : SadafSpace.s5,
                            ),
                            if (showPad) ...[
                              Text(
                                'لاکت',
                                style: SadafType.style(
                                  SadafType.h,
                                  FontWeight.w800,
                                  color: SadafColor.ink,
                                ),
                              ),
                              const SizedBox(height: SadafSpace.s1),
                            ],
                            Text(
                              _title,
                              textAlign: TextAlign.center,
                              style: SadafType.style(
                                SadafType.title,
                                FontWeight.w700,
                                color: SadafColor.ink,
                              ),
                            ),
                            if (_subtitle.isNotEmpty) ...[
                              const SizedBox(height: SadafSpace.s1),
                              Text(
                                _subtitle,
                                textAlign: TextAlign.center,
                                style: SadafType.style(
                                  SadafType.body,
                                  FontWeight.w500,
                                  color: SadafColor.ink2,
                                ),
                              ),
                            ],
                            if (showPad) ...[
                              SizedBox(
                                height: compact ? SadafSpace.s3 : SadafSpace.s6,
                              ),
                              // PIN digits cap at 1.3x text scale.
                              MediaQuery.withClampedTextScaling(
                                maxScaleFactor: 1.3,
                                child: SadafPinDots(
                                  length: _pinLength,
                                  filled: _pin.length,
                                  error: _pinError,
                                ),
                              ),
                              const SizedBox(height: SadafSpace.s2),
                              // Fixed height: the pad never jumps
                              // when a message appears.
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 24,
                                ),
                                child: Semantics(
                                  liveRegion: true,
                                  child: _statusLine(),
                                ),
                              ),
                              if (_mode == _LockMode.setup) ...[
                                const SizedBox(height: SadafSpace.s2),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 300,
                                  ),
                                  child: SadafSegmented(
                                    labels: const ['۴ رقم', '۶ رقم'],
                                    selectedIndex: _pinLength == 4 ? 0 : 1,
                                    onSelected: _busy
                                        ? (_) {}
                                        : (i) => setState(() {
                                            _pinLength = i == 0 ? 4 : 6;
                                            _pin = '';
                                          }),
                                  ),
                                ),
                              ],
                              SizedBox(
                                height: compact ? SadafSpace.s3 : SadafSpace.s5,
                              ),
                              MediaQuery.withClampedTextScaling(
                                maxScaleFactor: 1.3,
                                child: SadafKeypad(
                                  enabled: _padEnabled,
                                  onDigit: (d) => _press('$d'),
                                  onBackspace: _pin.isEmpty ? null : _backspace,
                                  onBiometric:
                                      _biometricReady &&
                                          _mode == _LockMode.unlock
                                      ? _biometricUnlock
                                      : null,
                                ),
                              ),
                              if (_mode == _LockMode.unlock) ...[
                                const SizedBox(height: SadafSpace.s3),
                                SadafPressable(
                                  onTap: _forgotPin,
                                  semanticLabel: 'رمز را فراموش کرده‌ام',
                                  child: Container(
                                    constraints: const BoxConstraints(
                                      minHeight: SadafSize.tap,
                                    ),
                                    alignment: Alignment.center,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: SadafSpace.s4,
                                    ),
                                    child: Text(
                                      'رمز را فراموش کرده‌ام',
                                      style: SadafType.style(
                                        SadafType.body,
                                        FontWeight.w600,
                                        color: SadafColor.accentText,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Audit H7: honest recovery guidance. There is no PIN reset
  /// (the PIN wraps the device key); the sheet explains the only
  /// routes without offering a wipe from the lock screen.
  void _forgotPin() {
    showSadafSheet<void>(
      context,
      semanticLabel: 'رمز را فراموش کرده‌ام',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s5,
          SadafSpace.s2,
          SadafSpace.s5,
          SadafSpace.s6,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'رمز را فراموش کرده‌ام',
              style: SadafType.style(
                SadafType.title,
                FontWeight.w800,
                color: SadafColor.ink,
              ),
            ),
            const SizedBox(height: SadafSpace.s3),
            Text(
              'رمز ورود قابل بازیابی نیست؛ داده‌های این دستگاه با '
              'همان رمز قفل شده‌اند. اگر اثر انگشت فعال است با آن '
              'وارد شوید. وگرنه تنها راه، پاک کردن داده برنامه از '
              'تنظیمات گوشی و شروع دوباره است؛ بعد از آن با حساب '
              'کاربری و کلید بازیابی، داده همگام‌سازی‌شده برمی‌گردد '
              'یا فایل پشتیبان را بازیابی می‌کنید. پیش از پاک کردن '
              'مطمئن شوید کلید بازیابی یا فایل پشتیبان را دارید، '
              'وگرنه داده‌ها از دست می‌روند.',
              style: SadafType.style(
                SadafType.body,
                FontWeight.w500,
                color: SadafColor.ink2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusLine() {
    if (_busy) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: SadafColor.accent,
            ),
          ),
          const SizedBox(width: SadafSpace.s2),
          Flexible(
            child: Text(
              'در حال بررسی',
              textAlign: TextAlign.center,
              style: SadafType.style(
                SadafType.body,
                FontWeight.w600,
                color: SadafColor.ink2,
              ),
            ),
          ),
        ],
      );
    }
    final style = SadafType.style(
      SadafType.body,
      FontWeight.w600,
      color: SadafColor.neg,
    );
    if (_lockedOut) {
      final seconds = _lockedUntil!
          .difference(DateTime.now())
          .inSeconds
          .clamp(1, 3600);
      return Text(
        _error == null
            ? '${toPersianDigits('$seconds')} ثانیه صبر کنید'
            : '$_error، ${toPersianDigits('$seconds')} ثانیه صبر کنید',
        style: style,
      );
    }
    if (_error != null) return Text(_error!, style: style);
    return const SizedBox.shrink();
  }
}
