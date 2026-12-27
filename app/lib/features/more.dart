// More launcher + grouped Settings, rebuilt Stage 10 (R-092,
// M01-M04): account card (real profile), all modules, setting
// groups one page each, lock and sign out. Settings persist via
// the shared notifiers (step 4.5); fingerprint, PIN length and
// auto-lock are real lock state (steps 4.2-4.3). No sample data:
// the name/initial come from the signed-in account and the
// version from core/app_version.dart (owner correction 3).
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/app_version.dart';
import '../core/biometric.dart';
import '../core/db/database.dart';
import '../core/money.dart' show toPersianDigits;
import '../core/sample_state.dart';
import '../core/settings.dart';
import '../design/accounting_ui.dart';
import '../design/components.dart';
import '../design/motion.dart';
import '../design/nav.dart';
import '../design/surfaces.dart';
import '../design/toast.dart';
import '../design/tokens.dart';
import 'account/auth_page.dart';
import 'account/auth_service.dart';
import 'account/sync_engine.dart' show syncStatus, SyncStatus;
import 'account/sync_key_service.dart';
import 'account/devices_page.dart';
import 'accounting/discrepancy_page.dart';
import 'accounting/senders_page.dart';
import 'accounting/sms_import_page.dart';
import 'accounting/sms_inbox.dart' show SmsPlatform;
import 'accounting/sms_tracking_page.dart';
import 'backup.dart';
import 'gallery.dart';

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(SadafPageRoute<void>(builder: (_) => page));

Widget _valueText(String value) => Text(
  value,
  style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
);

/// Choice sheet (M03): options as rows, check on the current one.
Future<String?> showChoiceSheet(
  BuildContext context, {
  required String title,
  required List<String> options,
  required String current,
}) => showSadafSheet<String>(
  context,
  semanticLabel: title,
  child: Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: sadafText(SadafType.title, FontWeight.w800)),
        const SizedBox(height: SadafSpace.s3),
        SadafList(
          children: [
            for (final option in options)
              SadafRow(
                title: option,
                trailing: option == current
                    ? const Icon(
                        Icons.check,
                        size: 20,
                        color: SadafColor.accentText,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(option),
              ),
          ],
        ),
      ],
    ),
  ),
);

/// Honest explainer sheet (recovery key, privacy, quiet hours):
/// facts only, nothing the app cannot actually do.
Future<void> _infoSheet(
  BuildContext context, {
  required String title,
  required List<(String, String)> facts,
}) => showSadafSheet<void>(
  context,
  semanticLabel: title,
  child: Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: sadafText(SadafType.title, FontWeight.w800)),
        const SizedBox(height: SadafSpace.s3),
        SadafList(
          children: [
            for (final (head, body) in facts)
              SadafRow(title: head, caption: body),
          ],
        ),
      ],
    ),
  ),
);

class MorePage extends StatefulWidget {
  const MorePage({
    super.key,
    this.onLock,
    this.onGoToTab,
    this.lockService,
    this.database,
    this.authService,
  });
  final VoidCallback? onLock;

  /// Module rows switch tabs (shell owns the tab index).
  final ValueChanged<int>? onGoToTab;
  final AppLockService? lockService;
  final LocketDatabase? database;
  final AuthService? authService;

  @override
  State<MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<MorePage> {
  AuthSession? _session;
  bool _signingOut = false;

  AuthService get _auth => widget.authService ?? AuthService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final session = await _auth.restoreSession();
      if (mounted) setState(() => _session = session);
    } catch (_) {
      // Secure storage unavailable: show the signed-out card.
    }
  }

  Future<void> _openAccount() async {
    await Navigator.of(context).push(
      SadafPageRoute<void>(
        builder: (_) =>
            AuthPage(service: widget.authService, database: widget.database),
      ),
    );
    await _load();
  }

  Future<void> _signOut() async {
    if (_session == null) {
      await _openAccount();
      return;
    }
    final confirmed = await showSadafSheet<bool>(
      context,
      semanticLabel: 'خروج از حساب',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'خروج از حساب؟',
              style: sadafText(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s2),
            Text(
              'همگام‌سازی متوقف می‌شود؛ داده‌های این دستگاه سر جایشان می‌مانند.',
              style: sadafText(SadafType.sm, FontWeight.w400, SadafColor.ink2),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafButton(
              label: 'خروج از حساب',
              kind: SadafButtonKind.danger,
              loading: _signingOut,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: SadafSpace.s2),
            SadafButton(
              label: 'انصراف',
              kind: SadafButtonKind.secondary,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _signingOut = true);
    try {
      // R-097 H5: constructing the key service registers the
      // centralized sign-out cleanup (cached data key) for this
      // database, so More can never leave it behind again.
      SyncKeyService(auth: _auth, database: widget.database);
      await _auth.signOut();
      syncStatus.value = const SyncStatus();
      if (!mounted) return;
      setState(() => _session = null);
      showSadafToast(context, message: 'از حساب خارج شدید');
    } catch (_) {
      if (mounted) {
        showSadafToast(context, message: 'خروج از حساب انجام نشد');
      }
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = _session?.email;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return ListenableBuilder(
      listenable: Listenable.merge([pendingSmsSenders, openDiscrepancies]),
      builder: (context, _) => ListView(
        padding: EdgeInsets.fromLTRB(16, 12, 16, wide ? 32 : 110),
        children: [
          SadafHeader(title: 'بیشتر', root: true),
          const SizedBox(height: SadafSpace.s3),
          SadafList(
            children: [
              SadafRow(
                title: email ?? 'حساب لاکت',
                caption: email == null
                    ? 'برای همگام‌سازی وارد حساب شوید'
                    : 'حساب لاکت',
                icon: Icons.person_outline,
                showChevron: true,
                onTap: _openAccount,
              ),
            ],
          ),
          const SadafSectionTitle('همه‌ی بخش‌ها'),
          SadafList(
            children: [
              for (var i = 0; i < sadafModules.length; i++)
                SadafRow(
                  title: sadafModules[i].title,
                  caption: 'در نوار پایین',
                  icon: sadafModules[i].icon,
                  showChevron: true,
                  // Bar order: home, accounts, notebook, vault, more.
                  onTap: widget.onGoToTab == null
                      ? null
                      : () => widget.onGoToTab!(i + 1),
                ),
            ],
          ),
          const SadafSectionTitle('تنظیمات'),
          SadafList(
            children: [
              for (final group in sadafSettingGroups)
                SadafRow(
                  title: group.title,
                  icon: group.icon,
                  showChevron: true,
                  onTap: () => _push(
                    context,
                    SettingsGroupPage(
                      groupId: group.id,
                      lockService: widget.lockService,
                      database: widget.database,
                      authService: widget.authService,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafList(
            children: [
              SadafRow(
                title: 'قفل کردن',
                icon: Icons.lock_outline,
                showChevron: true,
                onTap: widget.onLock,
              ),
              SadafRow(
                title: 'خروج از حساب',
                icon: Icons.logout_outlined,
                tone: SadafTone.neg,
                showChevron: true,
                onTap: _signingOut ? null : _signOut,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Settings registry (EXTENDING.md): one entry per group page.
const sadafSettingGroups = <SadafSettingGroup>[
  SadafSettingGroup(
    id: 'account',
    title: 'حساب',
    icon: Icons.person_outline,
    rowCount: 2,
  ),
  SadafSettingGroup(
    id: 'security',
    title: 'امنیت و قفل',
    icon: Icons.lock_outline,
    rowCount: 5,
  ),
  SadafSettingGroup(
    id: 'accounting',
    title: 'حسابداری',
    icon: Icons.account_balance_wallet_outlined,
    rowCount: 6,
  ),
  SadafSettingGroup(
    id: 'notifications',
    title: 'اعلان‌ها',
    icon: Icons.notifications_outlined,
    rowCount: 2,
  ),
  SadafSettingGroup(
    id: 'sync',
    title: 'همگام‌سازی و پشتیبان',
    icon: Icons.cloud_outlined,
    rowCount: 5,
  ),
  SadafSettingGroup(
    id: 'look',
    title: 'ظاهر و دسترسی‌پذیری',
    icon: Icons.visibility_outlined,
    rowCount: 3,
  ),
  SadafSettingGroup(
    id: 'about',
    title: 'درباره',
    icon: Icons.widgets_outlined,
    rowCount: 2,
  ),
];

/// Settings home (M02): the group list. More opens group pages
/// directly; this page is the same list with its own header.
class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    this.lockService,
    this.database,
    this.authService,
  });
  final AppLockService? lockService;
  final LocketDatabase? database;
  final AuthService? authService;

  @override
  Widget build(BuildContext context) => SadafPage(
    title: 'تنظیمات',
    caption: 'همه تنظیمات برنامه',
    children: [
      SadafList(
        children: [
          for (final group in sadafSettingGroups)
            SadafRow(
              title: group.title,
              icon: group.icon,
              showChevron: true,
              onTap: () => _push(
                context,
                SettingsGroupPage(
                  groupId: group.id,
                  lockService: lockService,
                  database: database,
                  authService: authService,
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

/// One settings group page (M02 states).
class SettingsGroupPage extends StatefulWidget {
  const SettingsGroupPage({
    super.key,
    required this.groupId,
    this.lockService,
    this.database,
    this.authService,
  });
  final String groupId;
  final AppLockService? lockService;
  final LocketDatabase? database;
  final AuthService? authService;

  @override
  State<SettingsGroupPage> createState() => _SettingsGroupPageState();
}

class _SettingsGroupPageState extends State<SettingsGroupPage> {
  int _pinLength = pinLengthFallbackSetting.value;
  bool? _fingerprintEnabled;
  BiometricAvailability? _fingerprintAvailability;
  bool _fingerprintBusy = false;
  String? _email;
  int _versionTaps = 0;

  int _textScale = textScalePercentSetting.value ?? 100;
  bool _textScaleInit = textScalePercentSetting.value != null;

  @override
  void initState() {
    super.initState();
    widget.lockService?.state().then((state) {
      if (mounted && state is AppLockLocked) {
        setState(() => _pinLength = state.pinLength);
      }
    });
    _loadFingerprint();
    // Auto-lock choice is persisted (step 4.3); show the real value.
    widget.lockService?.autoLockOption().then((option) {
      autoLockSetting.value = option.label;
    });
    (widget.authService ?? AuthService())
        .restoreSession()
        .then((session) {
          if (mounted) setState(() => _email = session?.email);
        })
        .catchError((_) {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_textScaleInit) return;
    _textScaleInit = true;
    // Start from the system text scale so opening Settings does not
    // suddenly shrink text on a large-text phone (audit). A size
    // the owner already chose wins over the system scale.
    final system = MediaQuery.textScalerOf(context).scale(100);
    _textScale = [
      100,
      130,
      160,
      200,
    ].reduce((a, b) => (system - a).abs() <= (system - b).abs() ? a : b);
  }

  Future<void> _loadFingerprint() async {
    final service = widget.lockService;
    if (service == null) return;
    final enabled = await service.biometricEnabled();
    final availability = await service.biometricAvailability();
    if (!mounted) return;
    setState(() {
      _fingerprintEnabled = enabled;
      _fingerprintAvailability = availability;
    });
  }

  Widget _toggle(
    ValueNotifier<bool> setting,
    String title, {
    String? caption,
  }) => ValueListenableBuilder<bool>(
    valueListenable: setting,
    builder: (context, value, _) => SadafRow(
      title: title,
      caption: caption,
      trailing: SadafSwitch(
        value: value,
        label: title,
        onChanged: (v) => setting.value = v,
      ),
      onTap: () => setting.value = !value,
    ),
  );

  /// Real fingerprint toggle (step 4.3): turning it on requires PIN
  /// confirmation first (M04 sheet), then the system finger prompt
  /// while the slot is written. Turning it off deletes the slot.
  Widget _fingerprintRow() {
    if (widget.lockService == null) {
      return _toggle(
        fingerprintFallbackSetting,
        'ورود با اثر انگشت',
        caption: 'در کنار رمز قفل',
      );
    }
    final available =
        _fingerprintAvailability == BiometricAvailability.available;
    final caption = switch (_fingerprintAvailability) {
      null => 'در حال بررسی',
      BiometricAvailability.available =>
        _fingerprintEnabled == true
            ? 'در کنار رمز قفل'
            : 'با تأیید رمز فعال می‌شود',
      BiometricAvailability.notEnrolled => 'اثر انگشتی روی گوشی ثبت نشده است',
      BiometricAvailability.windowsHelloUnsupported =>
        'Windows Hello در این نسخه پشتیبانی نمی‌شود؛ ورود فقط با رمز قفل است',
      _ => 'روی این دستگاه در دسترس نیست',
    };
    final enabled = _fingerprintEnabled ?? false;
    return SadafRow(
      title: 'ورود با اثر انگشت',
      caption: caption,
      trailing: SadafSwitch(
        value: enabled,
        label: 'ورود با اثر انگشت',
        onChanged: !available || _fingerprintBusy
            ? null
            : (v) => v ? _enableFingerprint() : _disableFingerprint(),
      ),
    );
  }

  Future<void> _disableFingerprint() async {
    setState(() => _fingerprintBusy = true);
    await widget.lockService!.disableBiometric();
    if (!mounted) return;
    setState(() {
      _fingerprintEnabled = false;
      _fingerprintBusy = false;
    });
    showSadafToast(context, message: 'ورود با اثر انگشت خاموش شد');
  }

  Future<void> _enableFingerprint() async {
    final pin = await showSadafSheet<String>(
      context,
      semanticLabel: 'تأیید رمز',
      child: const _PinConfirmSheet(),
    );
    if (pin == null || !mounted) return;
    setState(() => _fingerprintBusy = true);
    try {
      await widget.lockService!.enableBiometric(pin);
      if (!mounted) return;
      setState(() => _fingerprintEnabled = true);
      showSadafToast(context, message: 'ورود با اثر انگشت روشن شد');
    } on WrongPinException {
      _toast('رمز نادرست است');
    } on PinLockoutException {
      _toast('کمی صبر کنید و دوباره تلاش کنید');
    } on BiometricCancelledException {
      _toast('اثر انگشت لغو شد');
    } catch (_) {
      _toast('روشن کردن اثر انگشت انجام نشد');
    } finally {
      if (mounted) setState(() => _fingerprintBusy = false);
    }
  }

  void _toast(String message) {
    if (mounted) showSadafToast(context, message: message);
  }

  Widget _choiceRow(
    String title,
    ValueNotifier<String> setting,
    List<String> options, {
    String? caption,
  }) => ValueListenableBuilder<String>(
    valueListenable: setting,
    builder: (context, value, _) => SadafRow(
      title: title,
      caption: caption ?? value,
      showChevron: true,
      onTap: () async {
        final picked = await showChoiceSheet(
          context,
          title: title,
          options: options,
          current: value,
        );
        if (picked != null) setting.value = picked;
      },
    ),
  );

  List<Widget> _rows(BuildContext context) {
    final phone = SmsPlatform().isSupported;
    return switch (widget.groupId) {
      'account' => [
        SadafRow(
          title: 'پروفایل',
          caption: _email ?? 'حساب کاربری و همگام‌سازی',
          showChevron: true,
          onTap: () => _push(
            context,
            AuthPage(service: widget.authService, database: widget.database),
          ),
        ),
        SadafRow(
          title: 'دستگاه‌ها و نشست‌ها',
          caption: 'مدیریت نشست‌های واردشده',
          showChevron: true,
          onTap: () => _push(
            context,
            DevicesPage(service: widget.authService, database: widget.database),
          ),
        ),
      ],
      'security' => [
        SadafRow(
          title: 'طول رمز قفل',
          caption: widget.lockService == null
              ? 'به انتخاب شما'
              : 'هنگام ساخت رمز انتخاب شده است',
          trailing: _valueText(_pinLength == 4 ? '۴ رقم' : '۶ رقم'),
          onTap: widget.lockService == null
              ? () async {
                  final picked = await showChoiceSheet(
                    context,
                    title: 'طول رمز قفل',
                    options: const ['۴ رقم', '۶ رقم'],
                    current: _pinLength == 4 ? '۴ رقم' : '۶ رقم',
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      _pinLength = picked == '۴ رقم' ? 4 : 6;
                      pinLengthFallbackSetting.value = _pinLength;
                    });
                  }
                }
              : null,
        ),
        _fingerprintRow(),
        _choiceRow('قفل خودکار', autoLockSetting, const [
          'فوری',
          '۱ دقیقه',
          '۵ دقیقه',
          '۱۵ دقیقه',
        ]),
        _choiceRow('پاک‌سازی کلیپ‌بورد', clipboardClearSetting, const [
          '۱۰ ثانیه',
          '۳۰ ثانیه',
          '۶۰ ثانیه',
        ]),
        if (defaultTargetPlatform == TargetPlatform.windows)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 14),
            child: Text(
              'تاریخچه کلیپ‌بورد ویندوز ممکن است نسخه نگه دارد',
              style: TextStyle(fontSize: 12, color: SadafColor.ink2),
            ),
          ),
        SadafRow(
          title: 'کلید بازیابی',
          caption: 'فقط هنگام راه‌اندازی نشان داده می‌شود',
          showChevron: true,
          onTap: () => _infoSheet(
            context,
            title: 'کلید بازیابی',
            facts: const [
              (
                'فقط یک بار نشان داده می‌شود',
                'هنگام راه‌اندازی رمزنگاری همگام‌سازی؛ بعد از آن قابل مشاهده نیست',
              ),
              (
                'جای امن نگه دارید',
                'اگر رمز حساب و کلید بازیابی هر دو گم شوند، داده همگام‌شده خوانا نمی‌ماند',
              ),
            ],
          ),
        ),
      ],
      // HANDOFF entry points: senders, import and discrepancy open
      // from Settings -> accounting as well as Accounts.
      'accounting' => [
        ValueListenableBuilder<bool>(
          valueListenable: smsTrackingSetting,
          builder: (context, on, _) => SadafRow(
            title: 'پیامک‌های بانکی',
            caption: phone
                ? 'ثبت خودکار تراکنش از پیامک بانک'
                : 'فقط روی گوشی اندروید؛ اینجا از همگام‌سازی می‌رسد',
            trailing: phone ? _valueText(on ? 'روشن' : 'خاموش') : null,
            showChevron: true,
            onTap: () => _push(context, const SmsTrackingPage()),
          ),
        ),
        ValueListenableBuilder<int>(
          valueListenable: pendingSmsSenders,
          builder: (context, v, _) => SadafRow(
            title: 'فرستنده‌های پیامک',
            caption: 'تأیید و رد فرستنده‌های بانکی',
            trailing: v == 0
                ? null
                : SadafTag(
                    label: '${toPersianDigits('$v')} تازه',
                    tone: SadafTone.warn,
                  ),
            showChevron: true,
            onTap: () =>
                _push(context, SmsSendersPage(database: widget.database)),
          ),
        ),
        SadafRow(
          title: 'وارد کردن سه ماه اخیر',
          caption: phone
              ? 'پیامک‌های بانکی گذشته گوشی'
              : 'فقط روی گوشی اندروید',
          showChevron: true,
          onTap: () => _push(context, SmsImportPage(database: widget.database)),
        ),
        ValueListenableBuilder<int>(
          valueListenable: openDiscrepancies,
          builder: (context, v, _) => SadafRow(
            title: 'بازبینی مغایرت‌ها',
            caption: 'اصلاح موجودی با تأیید شما',
            trailing: v == 0
                ? null
                : SadafTag(label: toPersianDigits('$v'), tone: SadafTone.warn),
            showChevron: true,
            onTap: () =>
                _push(context, DiscrepancyPage(database: widget.database)),
          ),
        ),
        _toggle(
          categorySuggestSetting,
          'پیشنهاد خودکار دسته',
          caption: 'یادگیری از انتخاب‌های قبلی',
        ),
        _toggle(
          transferDetectSetting,
          'شناسایی انتقال بین حساب‌ها',
          caption: 'بر اساس مبلغ و زمان',
        ),
      ],
      'notifications' => [
        _toggle(
          silentNotificationsSetting,
          'اعلان بی‌صدا برای تراکنش‌ها',
          caption: phone ? null : 'فقط روی گوشی اندروید',
        ),
        SadafRow(
          title: 'ساعت سکوت',
          caption: '۲۳:۰۰ تا ۰۷:۰۰',
          showChevron: true,
          onTap: () => _infoSheet(
            context,
            title: 'ساعت سکوت',
            facts: const [('۲۳:۰۰ تا ۰۷:۰۰', 'اعلان بی‌صدا')],
          ),
        ),
      ],
      'sync' => [
        _toggle(autoSyncSetting, 'همگام‌سازی خودکار', caption: 'با Supabase'),
        _toggle(wifiOnlySetting, 'فقط با وای‌فای'),
        SadafRow(
          title: 'پشتیبان‌گیری و خروجی',
          caption: 'فایل رمزنگاری‌شده',
          showChevron: true,
          onTap: () => _push(context, BackupPage(database: widget.database)),
        ),
        SadafRow(
          title: 'کلید بازیابی',
          caption: 'فقط هنگام راه‌اندازی نشان داده می‌شود',
          showChevron: true,
          onTap: () => _infoSheet(
            context,
            title: 'کلید بازیابی',
            facts: const [
              (
                'فقط یک بار نشان داده می‌شود',
                'هنگام راه‌اندازی رمزنگاری همگام‌سازی؛ بعد از آن قابل مشاهده نیست',
              ),
            ],
          ),
        ),
      ],
      'look' => [
        _toggle(
          reduceTransparencySetting,
          'کاهش شفافیت',
          caption: 'سطح‌های شیشه‌ای کدر می‌شوند',
        ),
        _toggle(reduceMotionSetting, 'کاهش حرکت', caption: 'فقط محو شدن ساده'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'اندازه متن',
                      style: sadafText(SadafType.body, FontWeight.w600),
                    ),
                    Text(
                      'تا ۲۰۰٪',
                      style: sadafText(
                        SadafType.cap,
                        FontWeight.w400,
                        SadafColor.ink2,
                      ),
                    ),
                  ],
                ),
              ),
              _valueText('${toPersianDigits('$_textScale')}٪'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SadafSegmented(
            labels: const ['۱۰۰٪', '۱۳۰٪', '۱۶۰٪', '۲۰۰٪'],
            selectedIndex: [100, 130, 160, 200].indexOf(_textScale),
            onSelected: (i) => setState(() {
              _textScale = [100, 130, 160, 200][i];
              textScalePercentSetting.value = _textScale;
            }),
          ),
        ),
      ],
      _ => [
        SadafRow(
          title: 'نسخه',
          caption: 'نسخه‌ی نصب‌شده',
          trailing: _valueText(
            '\u2066${toPersianDigits(locketVersion).replaceAll('.', '٫')}\u2069',
          ),
          // Developer gallery (M08): seven taps on the version row.
          onTap: () {
            _versionTaps++;
            if (_versionTaps >= 7) {
              _versionTaps = 0;
              _push(context, const ComponentGalleryPage());
            }
          },
        ),
        SadafRow(
          title: 'حریم خصوصی و داده‌ها',
          caption: 'داده‌ها روی دستگاه رمزنگاری می‌شوند',
          showChevron: true,
          onTap: () => _infoSheet(
            context,
            title: 'حریم خصوصی و داده‌ها',
            facts: const [
              ('رمزنگاری روی دستگاه', 'داده‌ها روی سرور خوانا نیستند'),
              ('پیامک خام', 'فقط روی گوشی می‌ماند'),
            ],
          ),
        ),
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final group = sadafSettingGroups.firstWhere(
      (g) => g.id == widget.groupId,
      orElse: () => sadafSettingGroups.last,
    );
    // The text-size choice previews immediately on this page and
    // applies app-wide via main.dart once chosen (step 4.5).
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(_textScale / 100)),
      child: SadafPage(
        title: group.title,
        children: [SadafList(children: _rows(context))],
      ),
    );
  }
}

/// PIN confirmation sheet for enabling fingerprint (M04).
/// Returns the entered PIN; verification happens in the lock
/// service, which also enforces the wrong-PIN backoff.
class _PinConfirmSheet extends StatefulWidget {
  const _PinConfirmSheet();
  @override
  State<_PinConfirmSheet> createState() => _PinConfirmSheetState();
}

class _PinConfirmSheetState extends State<_PinConfirmSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _controller.text.trim();
    if (pin.length == 4 || pin.length == 6) {
      Navigator.of(context).pop(pin);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 4, 16, 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('تأیید رمز', style: sadafText(SadafType.title, FontWeight.w800)),
        const SizedBox(height: SadafSpace.s2),
        Text(
          'رمز قفل را وارد کنید',
          style: sadafText(SadafType.body, FontWeight.w600),
        ),
        Text(
          'برای روشن کردن ورود با اثر انگشت',
          style: sadafText(SadafType.sm, FontWeight.w400, SadafColor.ink2),
        ),
        const SizedBox(height: SadafSpace.s4),
        SadafField(
          label: '',
          controller: _controller,
          hint: '۱۲۳۴',
          obscure: true,
          ltr: true,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: SadafSpace.s4),
        SadafButton(label: 'تأیید', onTap: _submit),
      ],
    ),
  );
}
