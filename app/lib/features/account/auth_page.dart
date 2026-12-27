import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/secure_window.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/tokens.dart';
import '../vault/password_tools.dart' show vaultClipboard;
import 'auth_service.dart';
import 'device_service.dart';
import 'devices_page.dart';
import 'sync_crypto.dart';
import 'sync_engine.dart';
import 'sync_key_service.dart';
import 'sync_status_section.dart';

/// Account page (steps 8.2-8.3, R-018, R-039, R-040): invite-only
/// registration, sign-in, sign-out, and device-side sync
/// encryption setup. On first sign-in the data key is created
/// and the one-time recovery key is shown exactly once; on a new
/// device the account password (or, after a password change,
/// the recovery key) unlocks it.
///
/// L-19: no custom SMTP is configured, so account email
/// (confirmation / password reset) does not reach users. This
/// page therefore offers no email button and promises none;
/// the recovery tab explains honestly what the recovery key
/// can and cannot do until SMTP exists.
/// Daily use needs no extra prompt: the key is cached inside the
/// PIN-protected local database.
class AuthPage extends StatefulWidget {
  const AuthPage({
    super.key,
    this.service,
    this.database,
    this.syncKeys,
    this.devices,
    this.onReady,
    this.gateMode = false,
  });

  /// Onboarding gate (R-072): fired once when a session exists,
  /// sync encryption is ready and any one-time recovery key was
  /// saved, so the gate can move to the SMS step.
  final VoidCallback? onReady;

  /// Gate mode hides the devices section and starts on register:
  /// the first account is the main admin (R-073).
  final bool gateMode;

  /// Injectable for tests; production uses the build-time config.
  final AuthService? service;

  /// Encrypted local DB holding the cached sync data key.
  final LocketDatabase? database;

  /// Injectable for tests.
  final SyncKeyService? syncKeys;

  /// Injectable for tests.
  final DeviceService? devices;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

enum _Mode { signIn, register, reset }

class _AuthPageState extends State<AuthPage> {
  late final AuthService _service = widget.service ?? AuthService();
  late final SyncKeyService _keys =
      widget.syncKeys ??
      SyncKeyService(auth: _service, database: widget.database);
  late final DeviceService _devices =
      widget.devices ??
      DeviceService(auth: _service, database: widget.database);
  final _email = TextEditingController();
  final _inviteCode = TextEditingController();
  final _password = TextEditingController();
  final _keyPassword = TextEditingController();
  final _recoveryText = TextEditingController();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _newPasswordConfirm = TextEditingController();
  late _Mode _mode = widget.gateMode ? _Mode.register : _Mode.signIn;
  AuthSession? _session;
  SyncKeyStatus? _keyStatus;
  String? _recoveryKeyOnce;
  bool _secureHeld = false;
  bool _loading = true;
  bool _busy = false;
  bool _showPassword = false;
  String? _message;
  bool _messageIsError = false;
  String? _role;
  bool _readyFired = false;
  final _inviteEmail = TextEditingController();
  String? _createdInviteCode;
  bool _inviteBusy = false;
  String? _inviteError;

  @override
  void initState() {
    super.initState();
    syncStatus.addListener(_onSyncStatus);
    _restore();
  }

  /// If this device is revoked elsewhere, the engine signs out
  /// locally; collapse the open page to the sign-in form instead
  /// of showing a stale signed-in state (phase-8 audit).
  void _onSyncStatus() {
    if (!mounted || _session == null) return;
    if (syncStatus.value.phase != SyncPhase.revoked) return;
    _clearSecrets();
    setState(() {
      _session = null;
      _keyStatus = null;
      _message =
          'این دستگاه از حساب حذف شده است و دیگر همگام نمی‌شود. '
          'داده‌های روی دستگاه سر جایشان هستند؛ برای ادامه دوباره '
          'با رمز حسابتان وارد شوید.';
      _messageIsError = true;
    });
  }

  void _clearSecrets() {
    _password.clear();
    _inviteCode.clear();
    _keyPassword.clear();
    _recoveryText.clear();
    _currentPassword.clear();
    _newPassword.clear();
    _newPasswordConfirm.clear();
    _showPassword = false;
  }

  @override
  void dispose() {
    if (_secureHeld) SecureWindow.release();
    _email.dispose();
    _inviteCode.dispose();
    _password.dispose();
    _keyPassword.dispose();
    _recoveryText.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    _newPasswordConfirm.dispose();
    _inviteEmail.dispose();
    syncStatus.removeListener(_onSyncStatus);
    super.dispose();
  }

  void _holdSecureWindow(bool hold) {
    if (hold && !_secureHeld) {
      SecureWindow.acquire();
      _secureHeld = true;
    } else if (!hold && _secureHeld) {
      SecureWindow.release();
      _secureHeld = false;
    }
  }

  Future<void> _restore() async {
    AuthSession? session;
    try {
      session = await _service.restoreSession();
    } catch (_) {
      session = null;
    }
    if (!mounted) return;
    setState(() {
      _session = session;
      _loading = false;
    });
    if (session != null) await _loadKeyStatus(session);
  }

  void _maybeReady() {
    if (_readyFired || widget.onReady == null) return;
    if (_session == null ||
        _keyStatus != SyncKeyStatus.ready ||
        _recoveryKeyOnce != null) {
      return;
    }
    _readyFired = true;
    widget.onReady!();
  }

  Future<void> _loadRole(AuthSession session) async {
    final role = await _service.fetchRole(session);
    if (!mounted || _session?.userId != session.userId) return;
    setState(() => _role = role);
  }

  Future<void> _loadKeyStatus(AuthSession session) async {
    SyncKeyStatus status;
    try {
      status = await _keys.status(session);
    } on AuthException catch (e) {
      if (!mounted || _session?.userId != session.userId) return;
      if (e.failure == AuthFailure.deviceRevoked) {
        _clearSecrets();
        setState(() {
          _session = null;
          _keyStatus = null;
          _message = _failureText(e.failure);
          _messageIsError = true;
        });
        return;
      }
      status = SyncKeyStatus.unknownOffline;
      _setMessage(_failureText(e.failure), error: true);
    } on SyncCryptoException catch (e) {
      status = SyncKeyStatus.unknownOffline;
      _setMessage(_cryptoFailureText(e.failure), error: true);
    } catch (_) {
      status = SyncKeyStatus.unknownOffline;
    }
    if (!mounted || _session?.userId != session.userId) return;
    setState(() => _keyStatus = status);
    _loadRole(session);
    _maybeReady();
  }

  String _failureText(AuthFailure failure) => switch (failure) {
    AuthFailure.notConfigured => 'همگام‌سازی در این نسخه تنظیم نشده است.',
    AuthFailure.inviteRequired =>
      'برای ساختن حساب کد دعوت لازم است؛ ایمیل یا کد دعوت درست نیست.',
    AuthFailure.emailNotConfirmed =>
      'ایمیل این حساب هنوز تأیید نشده است و فرستادن ایمیل تأیید '
          'در حال حاضر در دسترس نیست؛ با ادمین هماهنگ کنید.',
    AuthFailure.invalidCredentials => 'ایمیل یا رمز عبور درست نیست.',
    AuthFailure.weakPassword =>
      'رمز عبور ضعیف است؛ دست‌کم ۱۰ نویسه با ترکیب حرف و عدد بگذارید.',
    AuthFailure.emailTaken =>
      'با این ایمیل قبلاً حساب ساخته شده است؛ وارد شوید.',
    AuthFailure.rateLimited =>
      'درخواست‌های زیادی فرستاده شد؛ کمی صبر کنید و دوباره تلاش کنید.',
    AuthFailure.deviceRevoked =>
      'این دستگاه از حساب حذف شده است و دیگر همگام نمی‌شود. '
          'داده‌های روی دستگاه سر جایشان هستند؛ برای ادامه دوباره '
          'با رمز حسابتان وارد شوید.',
    AuthFailure.offline =>
      'اتصال اینترنت نیست؛ برنامه آفلاین کار می‌کند و بعداً دوباره تلاش کنید.',
    AuthFailure.server => 'سرور موقتاً پاسخ نمی‌دهد؛ کمی بعد دوباره تلاش کنید.',
    AuthFailure.unknown => 'انجام نشد؛ دوباره تلاش کنید.',
  };

  String _cryptoFailureText(SyncCryptoFailure failure) => switch (failure) {
    SyncCryptoFailure.wrongSecret =>
      'این رمز یا کلید بازیابی، داده‌های همگام‌شده را باز نمی‌کند. '
          'اگر رمز حسابتان عوض شده است، با کلید بازیابی بازش کنید.',
    SyncCryptoFailure.invalidRecoveryKey =>
      'کلید بازیابی درست وارد نشده است؛ نویسه‌ها را دوباره بررسی کنید.',
    SyncCryptoFailure.corrupted =>
      'داده رمزنگاری‌شده روی سرور خوانا نیست؛ دوباره تلاش کنید.',
    SyncCryptoFailure.unsupported =>
      'این داده با نسخه تازه‌تری از برنامه ساخته شده است.',
  };

  void _setMessage(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _setMessage('ایمیل درست وارد کنید.', error: true);
      return;
    }
    if (_mode == _Mode.signIn && _password.text.isEmpty) {
      _setMessage('رمز عبور را وارد کنید.', error: true);
      return;
    }
    if (_mode == _Mode.register && _password.text.length < 10) {
      _setMessage('رمز عبور دست‌کم ۱۰ نویسه باشد.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      switch (_mode) {
        case _Mode.register:
          final registered = await _service.register(
            email,
            _password.text,
            inviteToken: _inviteCode.text,
          );
          _clearSecrets();
          if (!mounted) return;
          if (registered != null) {
            // Email confirmation off server-side (R-073): the
            // account is live immediately, first one as admin.
            syncStatus.value = const SyncStatus();
            try {
              await _devices.ensureRegistered(registered);
            } catch (_) {
              // Retried on the next sync.
            }
            if (!mounted) return;
            setState(() {
              _session = registered;
              _message = 'حساب ساخته شد و وارد شدید.';
              _messageIsError = false;
            });
            await _loadKeyStatus(registered);
          } else {
            setState(() {
              _mode = _Mode.signIn;
              // L-19: do not claim a confirmation email was
              // sent; none can reach the user yet.
              _message =
                  'حساب ساخته شد، اما ورود خودکار انجام نشد. با '
                  'رمزتان وارد شوید؛ اگر نشد، با ادمین هماهنگ کنید.';
              _messageIsError = false;
            });
          }
        case _Mode.signIn:
          final session = await _service.signIn(email, _password.text);
          _clearSecrets();
          syncStatus.value = const SyncStatus();
          // Register this device for the new session (step 8.5).
          try {
            await _devices.ensureRegistered(session);
          } on AuthException catch (e) {
            if (e.failure == AuthFailure.deviceRevoked) {
              await _keys.clearCachedKey(session.userId);
              await _service.signOut();
              _setMessage(_failureText(e.failure), error: true);
              return;
            }
            // Registration retries on the next sync; sign-in
            // itself already succeeded.
          }
          if (!mounted) return;
          setState(() {
            _session = session;
            _message = 'وارد حساب شدید.';
            _messageIsError = false;
          });
          await _loadKeyStatus(session);
        case _Mode.reset:
          // L-19: unreachable from the UI (the recovery tab has
          // no send button); kept honest if ever wired again --
          // no email is sent or promised.
          if (!mounted) return;
          setState(() {
            _mode = _Mode.signIn;
            _message = 'بازیابی رمز با ایمیل در حال حاضر در دسترس نیست.';
            _messageIsError = true;
          });
      }
    } on AuthException catch (e) {
      // L-03 compatibility: an account registered before the
      // UTF-8 transport fix with a non-ASCII password may have
      // a corrupted password on the server, so the correct
      // password now fails. Point at the honest recovery path
      // instead of a bare "wrong password".
      if (e.failure == AuthFailure.invalidCredentials &&
          _mode == _Mode.signIn &&
          _password.text.codeUnits.any((c) => c > 127)) {
        _setMessage(
          'ایمیل یا رمز عبور درست نیست. اگر این حساب پیش‌تر با '
          'رمز غیرانگلیسی ساخته شده باشد، ممکن است رمز روی سرور '
          'خراب ذخیره شده باشد؛ از دستگاهی که هنوز وارد حساب '
          'است رمز را عوض کنید، یا بخش «بازیابی رمز» را ببینید.',
          error: true,
        );
      } else {
        _setMessage(_failureText(e.failure), error: true);
      }
    } catch (_) {
      // L-03: never surface a raw exception (it can embed the
      // password); a plain Persian message instead.
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    if (_busy) return;
    final session = _session;
    setState(() => _busy = true);
    try {
      if (session != null) await _keys.clearCachedKey(session.userId);
      await _keys.clearOtherCachedKeys();
    } catch (_) {
      // Local sign-out below must still happen.
    }
    await _service.signOut();
    syncStatus.value = const SyncStatus();
    _clearSecrets();
    if (!mounted) return;
    setState(() {
      _session = null;
      _keyStatus = null;
      _busy = false;
      _message = 'از حساب خارج شدید؛ داده‌های روی دستگاه سر جایشان می‌مانند.';
      _messageIsError = false;
    });
  }

  /// Setup (first sign-in) or unlock with the account password the
  /// user re-enters here, so a restored session alone never
  /// creates or rotates wraps.
  Future<void> _setupOrUnlock() async {
    final session = _session;
    if (session == null) return;
    if (_keyPassword.text.isEmpty) {
      _setMessage('رمز عبور حسابتان را وارد کنید.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await _keys.setupOrUnlock(session, _keyPassword.text);
      _keyPassword.clear();
      if (!mounted) return;
      if (result.recoveryKeyText != null) {
        _holdSecureWindow(true);
        setState(() {
          _recoveryKeyOnce = result.recoveryKeyText;
          _keyStatus = SyncKeyStatus.ready;
        });
      } else {
        setState(() => _keyStatus = SyncKeyStatus.ready);
        _setMessage('رمزنگاری همگام‌سازی آماده است.');
        _maybeReady();
        await _syncNow();
      }
    } on SyncCryptoException catch (e) {
      _setMessage(_cryptoFailureText(e.failure), error: true);
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } catch (_) {
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockWithRecovery() async {
    final session = _session;
    if (session == null) return;
    if (_keyPassword.text.isEmpty) {
      _setMessage('رمز عبور فعلی حسابتان را هم وارد کنید.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _keys.unlockWithRecoveryKey(
        session,
        _recoveryText.text,
        _keyPassword.text,
      );
      _keyPassword.clear();
      _recoveryText.clear();
      if (!mounted) return;
      setState(() => _keyStatus = SyncKeyStatus.ready);
      _setMessage('داده‌های همگام‌شده با کلید بازیابی باز شدند.');
      _maybeReady();
      await _syncNow();
    } on SyncCryptoException catch (e) {
      _setMessage(_cryptoFailureText(e.failure), error: true);
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } catch (_) {
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _changePassword({
    void Function(String text, {bool error})? report,
  }) async {
    final say = report ?? _setMessage;
    final session = _session;
    if (session == null) return false;
    if (_currentPassword.text.isEmpty) {
      say('رمز عبور فعلی را وارد کنید.', error: true);
      return false;
    }
    if (_newPassword.text.length < 10) {
      say('رمز تازه دست‌کم ۱۰ نویسه با ترکیب حرف و عدد باشد.', error: true);
      return false;
    }
    if (_newPassword.text != _newPasswordConfirm.text) {
      say('رمز تازه و تکرارش یکی نیستند.', error: true);
      return false;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _keys.changePassword(
        session,
        _currentPassword.text,
        _newPassword.text,
      );
      _currentPassword.clear();
      _newPassword.clear();
      _newPasswordConfirm.clear();
      say('رمز عبور عوض شد و رمزنگاری همگام‌سازی با رمز تازه قفل شد.');
      return true;
    } on SyncCryptoException catch (e) {
      say(_cryptoFailureText(e.failure), error: true);
    } on AuthException catch (e) {
      say(_failureText(e.failure), error: true);
    } catch (_) {
      say('انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    return false;
  }

  // ---- Sadaf UI (S01-S10, R-092 Stage 9). Logic above is
  // untouched; this section is appearance only. ----

  TextStyle _title() => SadafType.style(SadafType.title, FontWeight.w800);

  TextStyle _body([Color color = SadafColor.ink2]) =>
      SadafType.style(SadafType.body, FontWeight.w500, color: color);

  Widget _sectionTitle(String text) => Text(text, style: _title());

  Widget? _messageBanner() {
    if (_message == null) return null;
    return Semantics(
      liveRegion: true,
      child: SadafBanner(
        text: _message!,
        icon: _messageIsError
            ? Icons.error_outline
            : Icons.check_circle_outline,
        tone: _messageIsError ? SadafTone.neg : SadafTone.pos,
      ),
    );
  }

  /// Confirm sheet (S08/S09): never a dialog.
  Future<bool> _confirmSheet({
    required String title,
    required String text,
    required String confirmLabel,
    required String cancelLabel,
    bool danger = false,
  }) async {
    final result = await showSadafSheet<bool>(
      context,
      semanticLabel: title,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: _title()),
            const SizedBox(height: SadafSpace.s3),
            Text(text, style: _body()),
            const SizedBox(height: SadafSpace.s5),
            SadafButton(
              label: confirmLabel,
              kind: danger ? SadafButtonKind.danger : SadafButtonKind.primary,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: SadafSpace.s2),
            SadafButton(
              label: cancelLabel,
              kind: SadafButtonKind.text,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final content = ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        if (!widget.gateMode) ...[
          SadafHeader(
            title: 'حساب کاربری',
            onBack: Navigator.of(context).canPop()
                ? () => Navigator.of(context).maybePop()
                : null,
          ),
          const SizedBox(height: SadafSpace.s3),
        ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.only(top: 24),
            child: SadafSkeleton(bars: 4),
          )
        else if (_recoveryKeyOnce != null) ...[
          if (_messageBanner() case final banner?) ...[
            banner,
            const SizedBox(height: SadafSpace.s4),
          ],
          _recoveryKeySheet(),
        ] else if (_session != null) ...[
          if (_messageBanner() case final banner?) ...[
            banner,
            const SizedBox(height: SadafSpace.s4),
          ],
          ..._signedInSections(),
        ] else if (!_service.isConfigured && !widget.gateMode) ...[
          const SadafBanner(
            text: 'همگام‌سازی در این نسخه تنظیم نشده است.',
            icon: Icons.cloud_off_outlined,
            tone: SadafTone.warn,
          ),
          const SizedBox(height: SadafSpace.s5),
          // R-097 visual audit: the page was a lone banner over
          // empty space; say what still works.
          const SadafEmptyState(
            icon: Icons.cloud_off_outlined,
            message:
                'این نسخه بدون حساب و همگام‌سازی کار می‌کند؛ '
                'همه داده‌ها فقط روی همین دستگاه و رمزنگاری‌شده '
                'می‌مانند. نسخه‌ای که همگام‌سازی در آن تنظیم شده '
                'باشد، ورود به حساب را همین‌جا نشان می‌دهد.',
          ),
        ] else
          _formCard(),
      ],
    );
    return PopScope(
      // The one-time recovery key must not be lost to a stray
      // back press (phase-8 audit).
      canPop: _recoveryKeyOnce == null,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _recoveryKeyOnce == null) return;
        final leave = await _confirmSheet(
          title: 'بدون ذخیره کلید خارج می‌شوید؟',
          text:
              'کلید بازیابی دیگر نشان داده نمی‌شود. اگر رمز حسابتان '
              'را فراموش کنید، داده‌های همگام‌شده برای همیشه خوانا '
              'نمی‌مانند.',
          confirmLabel: 'خارج می‌شوم',
          cancelLabel: 'می‌مانم و ذخیره می‌کنم',
          danger: true,
        );
        if (leave && context.mounted) {
          _holdSecureWindow(false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: widget.gateMode
            ? content
            : SadafAmbient(
                child: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: content,
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  /// Shown exactly once at setup (S07). The key is never stored;
  /// leaving without saving it means a forgotten account
  /// password makes synced data unreadable forever. The primary
  /// button label is the saving affirmation itself.
  Widget _recoveryKeySheet() {
    final keyText = _recoveryKeyOnce!;
    return SadafGlassPanel(
      alpha: const SadafGlass().sheetAlpha,
      blur: 34,
      radius: SadafRadius.sheet,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: SadafColor.ink2.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(SadafRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: SadafSpace.s4),
            _sectionTitle('کلید بازیابی'),
            const SizedBox(height: SadafSpace.s3),
            Text(
              'این کلید فقط همین یک بار نشان داده می‌شود. آن را جایی امن '
              'بنویسید و نگه دارید؛ اگر رمز حسابتان را فراموش کنید، فقط '
              'با همین کلید داده‌های همگام‌شده باز می‌شوند و بدون آن '
              'برای همیشه خوانا نمی‌مانند.',
              style: _body(),
            ),
            const SizedBox(height: SadafSpace.s4),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: SadafSpace.s4,
                vertical: SadafSpace.s4,
              ),
              decoration: BoxDecoration(
                color: SadafColor.surface,
                borderRadius: BorderRadius.circular(SadafRadius.lg),
                border: Border.all(color: SadafColor.edge),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText(
                  keyText,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: SadafType.family,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: SadafColor.ink,
                  ),
                ),
              ),
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'کپی کردن کلید',
              kind: SadafButtonKind.secondary,
              icon: Icons.copy_outlined,
              onTap: () async {
                try {
                  final delay = await vaultClipboard.copy(keyText);
                  _setMessage(
                    'کلید بازیابی کپی شد و '
                    '${toPersianDigits('${delay.inSeconds}')} ثانیه بعد '
                    'خودکار از حافظه موقت پاک می‌شود.',
                  );
                } catch (_) {
                  _setMessage(
                    'کپی انجام نشد؛ کلید را با دست بنویسید.',
                    error: true,
                  );
                }
              },
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'کلید بازیابی را ذخیره کردم',
              onTap: () async {
                _holdSecureWindow(false);
                setState(() => _recoveryKeyOnce = null);
                _setMessage('رمزنگاری همگام‌سازی آماده است.');
                _maybeReady();
                await _syncNow();
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _syncNow() async {
    final database = widget.database;
    if (database == null) {
      _setMessage('همگام‌سازی روی این صفحه در دسترس نیست.', error: true);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final engine = SyncEngine(db: database, auth: _service, keys: _keys);
      try {
        await engine.syncNow(manual: true);
      } finally {
        // Manual engines must not accumulate in the live set
        // (step 10.2).
        engine.stop();
      }
    } catch (_) {
      _setMessage('همگام‌سازی انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _accountSwitchButtons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SadafButton(
          label: 'داده‌های این دستگاه به حساب تازه برود',
          loading: _busy,
          onTap: _busy ? null : () => _confirmAccountSwitch(merge: true),
        ),
        const SizedBox(height: SadafSpace.s3),
        SadafButton(
          label: 'داده‌های این دستگاه پاک شود',
          kind: SadafButtonKind.danger,
          onTap: _busy ? null : () => _confirmAccountSwitch(merge: false),
        ),
      ],
    );
  }

  /// Merge uploads the previous account's data into the new
  /// account and wipe deletes it from this device; both are
  /// irreversible, so neither runs on a single tap (phase-8
  /// audit).
  Future<void> _confirmAccountSwitch({required bool merge}) async {
    final email = _session?.email ?? '';
    final confirmed = await _confirmSheet(
      title: merge
          ? 'داده‌ها به حساب تازه برود؟'
          : 'داده‌های این دستگاه پاک شود؟',
      text: merge
          ? 'همه داده‌های روی این دستگاه (حساب‌ها، دفترچه و '
                'گاوصندوق) به حساب $email فرستاده می‌شوند و '
                'دیگر از آن حساب جدا نمی‌شوند.'
          : 'همه داده‌های روی این دستگاه (حساب‌ها، دفترچه و '
                'گاوصندوق) برای همیشه پاک می‌شوند و فقط داده‌های '
                'حساب $email می‌آیند. این کار برگشت ندارد.',
      confirmLabel: merge ? 'بله، برود' : 'بله، پاک شود',
      cancelLabel: 'انصراف',
      danger: !merge,
    );
    if (confirmed) await _resolveAccountSwitch(merge: merge);
  }

  Future<void> _resolveAccountSwitch({required bool merge}) async {
    final database = widget.database;
    if (database == null) {
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final engine = SyncEngine(db: database, auth: _service, keys: _keys);
      try {
        await engine.resolveAccountSwitch(merge: merge);
      } finally {
        engine.stop();
      }
      if (syncStatus.value.phase == SyncPhase.accountSwitchBlocked) {
        _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
        return;
      }
      _setMessage(
        merge
            ? 'داده‌های این دستگاه با حساب تازه همگام می‌شوند.'
            : 'داده‌های قبلی این دستگاه پاک شد و حساب تازه همگام می‌شود.',
      );
    } catch (_) {
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  List<Widget> _signedInSections() {
    final session = _session!;
    final blocked = syncStatus.value.phase == SyncPhase.accountSwitchBlocked;
    return [
      if (blocked) ...[
        const SadafBanner(
          text:
              'روی این دستگاه داده‌های حساب قبلی هست و حساب تازه‌ای '
              'وارد شده است. همگام‌سازی تا انتخاب شما متوقف است:',
          icon: Icons.warning_amber_outlined,
          tone: SadafTone.warn,
        ),
        const SizedBox(height: SadafSpace.s3),
        _accountSwitchButtons(),
        const SizedBox(height: SadafSpace.s5),
      ],
      SadafList(
        children: [
          SadafRow(
            title: 'وارد حساب هستید',
            caption: session.email,
            icon: Icons.person_outline,
          ),
        ],
      ),
      const SizedBox(height: SadafSpace.s5),
      SadafSyncStatusSection(
        busy: _busy,
        onSyncNow: _syncNow,
        accountSwitch: blocked ? const SizedBox.shrink() : null,
      ),
      const SizedBox(height: SadafSpace.s5),
      _sectionTitle('رمزنگاری'),
      const SizedBox(height: SadafSpace.s3),
      ..._encryptionSection(),
      if (_role == 'admin') ...[
        const SizedBox(height: SadafSpace.s5),
        ..._adminInviteSection(),
      ],
      if (!widget.gateMode) ...[
        const SizedBox(height: SadafSpace.s5),
        SadafList(
          children: [
            SadafRow(
              title: 'دستگاه‌ها و نشست‌ها',
              icon: Icons.devices_outlined,
              showChevron: true,
              onTap: () => Navigator.of(context).push(
                SadafPageRoute<void>(
                  builder: (_) => DevicesPage(
                    service: _service,
                    database: widget.database,
                    devices: _devices,
                    onSignedOutEverywhere: () {
                      if (!mounted) return;
                      _clearSecrets();
                      syncStatus.value = const SyncStatus();
                      setState(() {
                        _session = null;
                        _keyStatus = null;
                        _message = 'از همه دستگاه‌ها خارج شدید.';
                        _messageIsError = false;
                      });
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: SadafSpace.s4),
      SadafButton(
        label: 'خروج از حساب',
        kind: SadafButtonKind.text,
        loading: _busy,
        onTap: _busy ? null : _signOut,
      ),
    ];
  }

  /// Main-admin invite creation (R-073, S10). Only the first
  /// account ever is admin; the server rejects invite creation
  /// from anyone else, this section is just the door.
  List<Widget> _adminInviteSection() {
    return [
      _sectionTitle('ادمین اصلی'),
      const SizedBox(height: SadafSpace.s2),
      Text(
        'شما ادمین اصلی لاکت هستید. برای اینکه کس دیگری بتواند '
        'حساب بسازد، ایمیلش را اینجا وارد کنید و کد دعوت را '
        'به او بدهید؛ کد ۳۰ روز اعتبار دارد و فقط یک بار کار می‌کند.',
        style: _body(),
      ),
      const SizedBox(height: SadafSpace.s4),
      SadafField(
        label: 'ایمیل دعوت‌شونده',
        controller: _inviteEmail,
        ltr: true,
        keyboardType: TextInputType.emailAddress,
        error: _inviteError,
        onChanged: (_) {
          if (_inviteError != null) setState(() => _inviteError = null);
        },
      ),
      const SizedBox(height: SadafSpace.s3),
      SadafButton(
        label: 'ساختن کد دعوت',
        kind: SadafButtonKind.secondary,
        loading: _inviteBusy,
        onTap: _inviteBusy ? null : _createInvite,
      ),
      if (_createdInviteCode != null) ...[
        const SizedBox(height: SadafSpace.s4),
        Container(
          padding: const EdgeInsets.all(SadafSpace.s4),
          decoration: BoxDecoration(
            color: SadafColor.surface,
            borderRadius: BorderRadius.circular(SadafRadius.lg),
            border: Border.all(color: SadafColor.edge),
            boxShadow: const [SadafShadow.surface],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'کد دعوت (فقط همین یک بار نشان داده می‌شود):',
                style: _body(),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: SadafSpace.s3),
              Directionality(
                textDirection: TextDirection.ltr,
                child: SelectableText(
                  _createdInviteCode!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: SadafType.family,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: SadafColor.ink,
                  ),
                ),
              ),
              const SizedBox(height: SadafSpace.s3),
              SadafButton(
                label: 'کپی کردن کد دعوت',
                kind: SadafButtonKind.secondary,
                icon: Icons.copy_outlined,
                onTap: () async {
                  try {
                    await vaultClipboard.copy(_createdInviteCode!);
                    _setMessage('کد دعوت کپی شد.');
                  } catch (_) {
                    _setMessage(
                      'کپی انجام نشد؛ کد را با دست بنویسید.',
                      error: true,
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Future<void> _createInvite() async {
    final session = _session;
    final email = _inviteEmail.text.trim();
    if (session == null) return;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      setState(() => _inviteError = 'ایمیل دعوت‌شونده را درست وارد کنید.');
      return;
    }
    setState(() {
      _inviteBusy = true;
      _createdInviteCode = null;
      _inviteError = null;
    });
    try {
      final code = await _service.createInvite(session, email);
      if (!mounted) return;
      setState(() => _createdInviteCode = code);
      _setMessage('کد دعوت ساخته شد؛ آن را به صاحب ایمیل بدهید.');
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } catch (_) {
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _inviteBusy = false);
    }
  }

  List<Widget> _encryptionSection() {
    switch (_keyStatus) {
      case null:
        return const [SadafSkeleton(bars: 2, barHeight: 52)];
      case SyncKeyStatus.ready:
        return [
          const SadafBanner(
            text:
                'رمزنگاری همگام‌سازی آماده است؛ داده‌ها پیش از فرستادن روی '
                'همین دستگاه رمزنگاری می‌شوند و سرور فقط متن رمزنگاری‌شده '
                'را نگه می‌دارد.',
            icon: Icons.shield_outlined,
            tone: SadafTone.pos,
          ),
          const SizedBox(height: SadafSpace.s3),
          SadafButton(
            label: 'تغییر رمز عبور حساب',
            kind: SadafButtonKind.secondary,
            onTap: _busy ? null : _openChangePasswordSheet,
          ),
        ];
      case SyncKeyStatus.needsSetup:
        return [
          Text(
            'برای همگام‌سازی، داده‌ها روی همین دستگاه رمزنگاری می‌شوند '
            'تا سرور نتواند آن‌ها را بخواند. در پایان یک کلید بازیابی '
            'می‌گیرید که فقط یک بار نشان داده می‌شود. رمز عبور حسابتان '
            'را برای ساختن قفل رمزنگاری وارد کنید.',
            style: _body(),
          ),
          const SizedBox(height: SadafSpace.s4),
          _passwordField(_keyPassword, 'رمز عبور حساب'),
          const SizedBox(height: SadafSpace.s3),
          SadafButton(
            label: 'راه‌اندازی رمزنگاری همگام‌سازی',
            loading: _busy,
            onTap: _busy ? null : _setupOrUnlock,
          ),
        ];
      case SyncKeyStatus.locked:
        return [
          Text(
            'داده‌های همگام‌شده روی این دستگاه هنوز قفل‌اند. با رمز '
            'عبور حساب بازشان کنید؛ اگر رمز حسابتان عوض شده است، '
            'کلید بازیابی و رمز فعلی را وارد کنید.',
            style: _body(),
          ),
          const SizedBox(height: SadafSpace.s4),
          _passwordField(_keyPassword, 'رمز عبور حساب'),
          const SizedBox(height: SadafSpace.s3),
          SadafButton(
            label: 'باز کردن با رمز عبور حساب',
            loading: _busy,
            onTap: _busy ? null : _setupOrUnlock,
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafField(
            label: 'کلید بازیابی',
            controller: _recoveryText,
            ltr: true,
          ),
          const SizedBox(height: SadafSpace.s2),
          Text(
            'اگر رمز حسابتان عوض شده است، رمز فعلی بالا و '
            'کلید بازیابی را اینجا وارد کنید.',
            style: SadafType.style(
              SadafType.sm,
              FontWeight.w500,
              color: SadafColor.ink2,
            ),
          ),
          const SizedBox(height: SadafSpace.s3),
          SadafButton(
            label: 'باز کردن با کلید بازیابی',
            kind: SadafButtonKind.secondary,
            loading: _busy,
            onTap: _busy ? null : _unlockWithRecovery,
          ),
        ];
      case SyncKeyStatus.unknownOffline:
        return [
          const SadafBanner(
            text:
                'وضعیت رمزنگاری همگام‌سازی معلوم نشد؛ اینترنت را بررسی '
                'کنید و دوباره تلاش کنید. داده‌های روی دستگاه سر '
                'جایشان هستند.',
            icon: Icons.cloud_off_outlined,
            tone: SadafTone.warn,
          ),
          const SizedBox(height: SadafSpace.s3),
          SadafButton(
            label: 'تلاش دوباره',
            kind: SadafButtonKind.secondary,
            icon: Icons.refresh_outlined,
            loading: _busy,
            onTap: _busy || _session == null
                ? null
                : () => _loadKeyStatus(_session!),
          ),
        ];
    }
  }

  /// Change-password sheet (S06 ready state): the three fields
  /// live here, validation stays inline in the sheet.
  Future<void> _openChangePasswordSheet() async {
    String? sheetError;
    var sheetBusy = false;
    await showSadafSheet<void>(
      context,
      semanticLabel: 'تغییر رمز عبور حساب',
      child: StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sectionTitle('تغییر رمز عبور حساب'),
              const SizedBox(height: SadafSpace.s4),
              if (sheetError != null) ...[
                SadafBanner(
                  text: sheetError!,
                  icon: Icons.error_outline,
                  tone: SadafTone.neg,
                ),
                const SizedBox(height: SadafSpace.s4),
              ],
              _passwordField(_currentPassword, 'رمز عبور فعلی'),
              const SizedBox(height: SadafSpace.s3),
              _passwordField(_newPassword, 'رمز عبور تازه'),
              const SizedBox(height: SadafSpace.s3),
              _passwordField(_newPasswordConfirm, 'تکرار رمز عبور تازه'),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'تغییر رمز عبور',
                loading: sheetBusy,
                onTap: sheetBusy
                    ? null
                    : () async {
                        setSheetState(() {
                          sheetBusy = true;
                          sheetError = null;
                        });
                        final ok = await _changePassword(
                          report: (text, {bool error = false}) {
                            if (error) {
                              setSheetState(() => sheetError = text);
                            } else {
                              _setMessage(text);
                            }
                          },
                        );
                        if (!sheetContext.mounted) return;
                        if (ok) {
                          Navigator.of(sheetContext).pop();
                        } else {
                          setSheetState(() => sheetBusy = false);
                        }
                      },
              ),
              const SizedBox(height: SadafSpace.s2),
              SadafButton(
                label: 'انصراف',
                kind: SadafButtonKind.text,
                onTap: sheetBusy
                    ? null
                    : () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        ),
      ),
    );
    _currentPassword.clear();
    _newPassword.clear();
    _newPasswordConfirm.clear();
  }

  Widget _passwordField(TextEditingController controller, String label) {
    return SadafField(
      label: label,
      controller: controller,
      ltr: true,
      obscure: true,
      autofillHints: const [AutofillHints.password],
    );
  }

  Widget _formCard() {
    // Sadaf account form (S01-S03; E05 gate reuses it). No
    // «بعداً انجام می‌دهم» skip: the gate is mandatory (R-072),
    // owner rule wins over the prototype's skip label.
    final modes = [_Mode.signIn, _Mode.register, _Mode.reset];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SadafSegmented(
          labels: const ['ورود', 'ثبت‌نام', 'بازیابی رمز'],
          selectedIndex: modes.indexOf(_mode),
          onSelected: _busy
              ? (_) {}
              : (i) => setState(() {
                  _mode = modes[i];
                  _message = null;
                  _clearSecrets();
                }),
        ),
        const SizedBox(height: SadafSpace.s4),
        Text(switch (_mode) {
          _Mode.signIn => 'با ایمیل و رمز حسابتان وارد شوید.',
          _Mode.register =>
            'اولین حساب، ادمین اصلی لاکت می‌شود و کد دعوت '
                'نمی‌خواهد. حساب‌های بعدی فقط با کد دعوتی که '
                'ادمین می‌سازد ساخته می‌شوند.',
          // L-19: no email can be sent yet, so this tab
          // explains the real recovery paths instead of
          // promising a reset link that would never arrive.
          _Mode.reset =>
            'بازیابی رمز با ایمیل در حال حاضر در دسترس نیست و '
                'ایمیلی فرستاده نمی‌شود. اگر روی دستگاهی هنوز وارد '
                'حسابتان هستید، همان‌جا از بخش حساب رمز را عوض '
                'کنید. کلید بازیابی‌ای که هنگام راه‌اندازی '
                'رمزنگاری گرفتید، بعد از ورود با رمز فعلی '
                'داده‌های همگام‌شده را باز می‌کند؛ اما به‌تنهایی '
                'جای رمز فراموش‌شده را نمی‌گیرد و با آن نمی‌شود '
                'وارد حساب شد، پس آن را امن نگه دارید.',
        }, style: _body()),
        if (_messageBanner() case final banner?) ...[
          const SizedBox(height: SadafSpace.s4),
          banner,
        ],
        if (_mode != _Mode.reset) ...[
          const SizedBox(height: SadafSpace.s5),
          SadafField(
            label: 'ایمیل',
            controller: _email,
            ltr: true,
            autofocus: MediaQuery.sizeOf(context).width >= 600,
            textInputAction: TextInputAction.next,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
          ),
        ],
        if (_mode != _Mode.reset) ...[
          const SizedBox(height: SadafSpace.s4),
          SadafField(
            label: 'رمز عبور',
            controller: _password,
            ltr: true,
            obscure: !_showPassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!_busy && _service.isConfigured) _submit();
            },
            autofillHints: [
              _mode == _Mode.register
                  ? AutofillHints.newPassword
                  : AutofillHints.password,
            ],
            suffix: IconButton(
              tooltip: _showPassword ? 'پنهان کردن رمز عبور' : 'نمایش رمز عبور',
              icon: Icon(
                _showPassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: SadafColor.ink2,
              ),
              onPressed: () => setState(() => _showPassword = !_showPassword),
            ),
          ),
          if (_mode == _Mode.register) ...[
            const SizedBox(height: SadafSpace.s2),
            Text(
              'رمز عبور دست‌کم ۱۰ نویسه با ترکیب حرف و عدد باشد.',
              style: SadafType.style(
                SadafType.sm,
                FontWeight.w500,
                color: SadafColor.ink2,
              ),
            ),
          ],
        ],
        if (_mode == _Mode.register) ...[
          const SizedBox(height: SadafSpace.s4),
          SadafField(
            label: 'کد دعوت (اگر دارید)',
            controller: _inviteCode,
            ltr: true,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!_busy && _service.isConfigured) _submit();
            },
          ),
        ],
        if (!_service.isConfigured) ...[
          const SizedBox(height: SadafSpace.s4),
          const SadafBanner(
            text: 'همگام‌سازی در این نسخه تنظیم نشده است.',
            icon: Icons.error_outline,
            tone: SadafTone.neg,
          ),
        ],
        const SizedBox(height: SadafSpace.s5),
        SadafButton(
          label: switch (_mode) {
            _Mode.signIn => 'ورود',
            _Mode.register => 'ساختن حساب',
            _Mode.reset => 'رفتن به ورود',
          },
          loading: _busy,
          onTap: _mode == _Mode.reset
              ? () => setState(() {
                  _mode = _Mode.signIn;
                  _message = null;
                })
              : (_busy || !_service.isConfigured ? null : _submit),
        ),
      ],
    );
  }
}
