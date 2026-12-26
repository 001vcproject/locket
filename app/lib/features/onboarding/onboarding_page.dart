import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/settings.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/entry.dart';
import '../../design/tokens.dart';
import '../account/auth_page.dart';
import '../account/auth_service.dart';
import '../accounting/sender_approval.dart';
import '../accounting/senders_page.dart'
    show SmsSendersPage, senderReviewDetails;
import '../accounting/sms_import.dart';
import '../accounting/sms_inbox.dart';
import 'permissions.dart';

/// Mandatory onboarding gate (R-072), Sadaf entry UI (Stage 8,
/// E03-E06): welcome, permissions, account creation/sign-in +
/// encryption, then bank-SMS discovery. The gate runs before the
/// tabs for fresh installs and for existing PIN installs with no
/// account, without wiping local data. Logic unchanged from the
/// pre-Sadaf gate; only the UI layer is rebuilt.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.database,
    required this.onDone,
    this.permissions,
    this.authService,
    this.smsPlatform,
    this.importProvider,
    this.startStep = 0,
  });

  final LocketDatabase database;
  final VoidCallback onDone;

  /// Injectable for tests.
  final PermissionsPlatform? permissions;
  final AuthService? authService;
  final SmsPlatform? smsPlatform;
  final SmsInboxProvider? importProvider;

  /// 0 permissions, 1 account, 2 SMS discovery. The lock page
  /// skips steps already satisfied (e.g. permissions granted).
  final int startStep;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with WidgetsBindingObserver {
  late final PermissionsPlatform _permissions =
      widget.permissions ?? MethodChannelPermissions();
  late int _step = widget.startStep;

  /// E03 welcome shows only when the gate starts at permissions;
  /// resumed gates go straight to their step.
  late bool _welcome = widget.startStep == 0;
  PermissionStatus? _status;
  bool _autostartConfirmed = false;
  bool _busy = false;
  String? _message;

  // SMS discovery state.
  bool _importing = false;
  SmsImportResult? _importResult;
  List<SenderReview> _pendingSenders = const [];

  /// Banks found so far during the scan (tags pop in, MOTION #11).
  final _foundBanks = <String>{};
  int _lastTagScan = -1;

  static const _stepTitles = [
    'دسترسی‌های لازم',
    'ساختن حساب',
    'شناسایی پیامک‌های بانکی',
  ];

  /// Display step of 4 (welcome is step 1).
  int get _displayStep => _welcome ? 1 : _step + 2;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
    _loadAutostartConfirmed();
    // R-080 root cause: resuming at step 3 (account ready,
    // onboarding unfinished, e.g. after auto-lock/restart) never
    // started the import, leaving a blank step with no controls.
    if (_step == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runImport());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from a system settings screen (exact alarm,
    // battery, autostart) re-checks every grant (R-072).
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final status = await _permissions.status();
    if (!mounted) return;
    setState(() => _status = status);
    if (status.sms) {
      // Permission in hand means tracking on: the receiver prefs
      // mirror is what the background receiver checks (R-074).
      smsTrackingSetting.value = true;
      unawaited(_permissions.setPersistentNotification(true));
      final platform = widget.smsPlatform ?? SmsPlatform();
      await platform.setReceiverPrefs(
        trackingEnabled: true,
        silentNotifications: silentNotificationsSetting.value,
      );
    }
  }

  Future<void> _loadAutostartConfirmed() async {
    final row =
        await (widget.database.select(widget.database.appMeta)
              ..where((t) => t.key.equals('onboarding.autostartConfirmed.v1')))
            .getSingleOrNull();
    if (!mounted || row == null) return;
    setState(() => _autostartConfirmed = row.value == 'true');
  }

  Future<void> _setAutostartConfirmed(bool value) async {
    setState(() => _autostartConfirmed = value);
    await widget.database
        .into(widget.database.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: 'onboarding.autostartConfirmed.v1',
            value: '$value',
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> _finish() async {
    await widget.database
        .into(widget.database.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: 'onboarding.done.v1',
            value: 'true',
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    widget.onDone();
  }

  bool get _permissionsDone {
    final status = _status;
    if (status == null) return false;
    if (!status.supported) return true;
    return status.requiredGranted &&
        status.exactAlarm &&
        (status.batteryExempt || _batterySkipped) &&
        (!status.isXiaomi || _autostartConfirmed || _autostartSkipped);
  }

  bool _batterySkipped = false;
  bool _autostartSkipped = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SadafAmbient(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      SadafSpace.s5,
                      SadafSpace.s5,
                      SadafSpace.s5,
                      SadafSpace.s2,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'گام ${toPersianDigits('$_displayStep')} از '
                          '${toPersianDigits('4')}',
                          style: SadafType.style(
                            SadafType.sm,
                            FontWeight.w600,
                            color: SadafColor.ink2,
                          ),
                        ),
                        const SizedBox(height: SadafSpace.s2),
                        // Progress segments (E03-E06 header).
                        Row(
                          children: [
                            for (var i = 0; i < 4; i++) ...[
                              Expanded(
                                child: AnimatedContainer(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : SadafMotionToken.slow,
                                  height: 5,
                                  decoration: BoxDecoration(
                                    color: i < _displayStep
                                        ? SadafColor.accent
                                        : SadafColor.track,
                                    borderRadius: BorderRadius.circular(
                                      SadafRadius.pill,
                                    ),
                                  ),
                                ),
                              ),
                              if (i < 3) const SizedBox(width: SadafSpace.s2),
                            ],
                          ],
                        ),
                        const SizedBox(height: SadafSpace.s5),
                        Text(
                          _welcome ? 'به لاکت خوش آمدید' : _stepTitles[_step],
                          style: SadafType.style(
                            SadafType.h,
                            FontWeight.w800,
                            color: SadafColor.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _welcome
                        ? _welcomeStep()
                        : switch (_step) {
                            0 => _permissionsStep(),
                            1 => AuthPage(
                              database: widget.database,
                              service: widget.authService,
                              gateMode: true,
                              onReady: () {
                                if (!mounted) return;
                                setState(() => _step = 2);
                                _runImport();
                              },
                            ),
                            _ => _smsStep(),
                          },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// E03 welcome: emblem, step list (Android) or notice (Windows).
  Widget _welcomeStep() {
    final status = _status;
    final windows = status != null && !status.supported;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        SadafSpace.s5,
        SadafSpace.s4,
        SadafSpace.s5,
        SadafSpace.s8,
      ),
      children: [
        const Center(child: SadafEmblem()),
        const SizedBox(height: SadafSpace.s6),
        if (windows) ...[
          SadafBanner(
            text:
                'دسترسی پیامک و اعلان فقط روی گوشی اندروید است؛ '
                'تراکنش‌ها از گوشی شما همگام می‌شوند و اینجا دیده '
                'می‌شوند. برای ادامه حساب بسازید.',
            icon: Icons.info_outline,
          ),
          const SizedBox(height: SadafSpace.s5),
          SadafButton(
            label: 'ادامه: ساختن حساب',
            onTap: () => setState(() {
              _welcome = false;
              _step = 1;
            }),
          ),
        ] else ...[
          SadafList(
            children: const [
              SadafRow(title: 'دسترسی‌های لازم', icon: Icons.shield_outlined),
              SadafRow(title: 'ساختن حساب', icon: Icons.person_outline),
              SadafRow(
                title: 'شناسایی پیامک‌های بانکی',
                icon: Icons.sms_outlined,
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s5),
          SadafButton(
            label: 'ادامه',
            onTap: () => setState(() => _welcome = false),
          ),
        ],
      ],
    );
  }

  Widget _permissionsStep() {
    final status = _status;
    if (status == null) {
      return const Center(
        child: CircularProgressIndicator(color: SadafColor.accent),
      );
    }
    if (!status.supported) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s5,
          SadafSpace.s2,
          SadafSpace.s5,
          SadafSpace.s8,
        ),
        children: [
          const SadafBanner(
            text:
                'دسترسی پیامک و اعلان فقط روی گوشی اندروید است؛ '
                'تراکنش‌ها از گوشی شما همگام می‌شوند و اینجا دیده '
                'می‌شوند. برای ادامه حساب بسازید.',
            icon: Icons.info_outline,
          ),
          const SizedBox(height: SadafSpace.s5),
          SadafButton(
            label: 'ادامه: ساختن حساب',
            onTap: () => setState(() => _step = 1),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        SadafSpace.s5,
        SadafSpace.s2,
        SadafSpace.s5,
        SadafSpace.s8,
      ),
      children: [
        Text(
          'برای اینکه لاکت درست کار کند، این دسترسی‌ها لازم‌اند. '
          'بدون دسترسی پیامک، تراکنش‌های بانکی شناسایی نمی‌شوند.',
          style: SadafType.style(
            SadafType.body,
            FontWeight.w500,
            color: SadafColor.ink2,
          ),
        ),
        const SizedBox(height: SadafSpace.s5),
        _permissionRow(
          icon: Icons.sms_outlined,
          title: 'پیامک‌های بانکی',
          why:
              'خواندن پیامک بانک برای ثبت تراکنش و موجودی. '
              'متن پیامک از گوشی بیرون نمی‌رود.',
          granted: status.sms,
          required: true,
          onTap: () async {
            setState(() => _busy = true);
            final granted = await _permissions.requestSms();
            if (!mounted) return;
            setState(() => _busy = false);
            if (!granted) {
              setState(
                () => _message =
                    'دسترسی پیامک داده نشد؛ بدون آن حساب‌ها کار '
                    'نمی‌کنند. اگر پنجره‌ای نیامد، از تنظیمات برنامه '
                    'دسترسی پیامک را روشن کنید.',
              );
            }
            await _refreshStatus();
          },
        ),
        _permissionRow(
          icon: Icons.notifications_outlined,
          title: 'اعلان‌ها',
          why: 'خبر بی‌صدای تراکنش تازه و یادآوری‌ها.',
          granted: status.notifications,
          required: true,
          onTap: () async {
            await _permissions.requestNotifications();
            await _refreshStatus();
          },
        ),
        _permissionRow(
          icon: Icons.alarm_outlined,
          title: 'زنگ دقیق یادآوری',
          why: 'یادآوری‌ها دقیقاً سر وقت برسند، حتی وقتی برنامه بسته است.',
          granted: status.exactAlarm,
          required: true,
          onTap: () async {
            await _permissions.openExactAlarmSettings();
          },
        ),
        _permissionRow(
          icon: Icons.battery_charging_full_outlined,
          title: 'بدون محدودیت باتری',
          why:
              'شیائومی برنامه را برای صرفه‌جویی باتری می‌بندد و '
              'پیامک بانکی از دست می‌رود؛ این گزینه جلویش را می‌گیرد.',
          granted: status.batteryExempt,
          required: false,
          skipped: _batterySkipped,
          onTap: () async {
            await _permissions.requestBatteryExemption();
          },
          onSkip: () => setState(() => _batterySkipped = true),
        ),
        if (status.isXiaomi)
          _permissionRow(
            icon: Icons.rocket_launch_outlined,
            title: 'شروع خودکار (اتواستارت)',
            why:
                'در تنظیمات شیائومی، «شروع خودکار» لاکت را روشن '
                'کنید تا بعد از روشن شدن گوشی هم پیامک‌ها ثبت شوند.',
            granted: _autostartConfirmed,
            required: false,
            skipped: _autostartSkipped,
            actionLabel: 'باز کردن تنظیمات شیائومی',
            onTap: () async {
              final opened = await _permissions.openAutostartSettings();
              if (!mounted) return;
              if (!opened) {
                setState(
                  () => _message =
                      'صفحه شروع خودکار باز نشد؛ دستی بروید: تنظیمات '
                      'گوشی ← برنامه‌ها ← لاکت ← شروع خودکار را روشن کنید.',
                );
              }
            },
            confirmLabel: 'روشنش کردم',
            onConfirm: () => _setAutostartConfirmed(true),
            onSkip: () => setState(() => _autostartSkipped = true),
          ),
        if (_message != null) ...[
          const SizedBox(height: SadafSpace.s3),
          Semantics(
            liveRegion: true,
            child: SadafBanner(
              text: _message!,
              icon: Icons.error_outline,
              tone: SadafTone.neg,
            ),
          ),
          SadafButton(
            label: 'باز کردن تنظیمات برنامه',
            kind: SadafButtonKind.text,
            onTap: () => _permissions.openAppSettings(),
          ),
        ],
        const SizedBox(height: SadafSpace.s4),
        SadafButton(
          label: 'ادامه: ساختن حساب',
          onTap: _permissionsDone && !_busy
              ? () => setState(() => _step = 1)
              : null,
        ),
        if (!_permissionsDone)
          Padding(
            padding: const EdgeInsets.only(top: SadafSpace.s2),
            child: Text(
              'اول دسترسی‌های لازم را بدهید؛ دکمه ادامه بعد از آن روشن می‌شود.',
              textAlign: TextAlign.center,
              style: SadafType.style(
                SadafType.sm,
                FontWeight.w500,
                color: SadafColor.ink2,
              ),
            ),
          ),
      ],
    );
  }

  Widget _permissionRow({
    required IconData icon,
    required String title,
    required String why,
    required bool granted,
    required bool required,
    required VoidCallback onTap,
    bool skipped = false,
    String actionLabel = 'دادن دسترسی',
    String? confirmLabel,
    VoidCallback? onConfirm,
    VoidCallback? onSkip,
  }) {
    final done = granted || skipped;
    final (tagLabel, tagTone) = granted
        ? ('داده شده', SadafTone.pos)
        : skipped
        ? ('بعداً', SadafTone.warn)
        : required
        ? ('لازم است', SadafTone.warn)
        : ('پیشنهادی', SadafTone.normal);
    return Padding(
      padding: const EdgeInsets.only(bottom: SadafSpace.s3),
      child: Container(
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
            Row(
              children: [
                Container(
                  width: SadafSize.icoBox,
                  height: SadafSize.icoBox,
                  decoration: BoxDecoration(
                    color: SadafColor.accentSoft,
                    borderRadius: BorderRadius.circular(SadafRadius.md),
                  ),
                  child: Icon(
                    icon,
                    size: SadafSize.icon,
                    color: SadafColor.accentText,
                  ),
                ),
                const SizedBox(width: SadafSpace.s3),
                Expanded(
                  child: Text(
                    title,
                    style: SadafType.style(
                      SadafType.title,
                      FontWeight.w700,
                      color: SadafColor.ink,
                    ),
                  ),
                ),
                SadafTag(label: tagLabel, tone: tagTone),
              ],
            ),
            const SizedBox(height: SadafSpace.s2),
            Text(
              why,
              style: SadafType.style(
                SadafType.body,
                FontWeight.w500,
                color: SadafColor.ink2,
              ),
            ),
            if (!done) ...[
              const SizedBox(height: SadafSpace.s3),
              SadafButton(
                label: actionLabel,
                kind: SadafButtonKind.secondary,
                onTap: _busy ? null : onTap,
              ),
              if (confirmLabel != null && onConfirm != null)
                SadafButton(
                  label: confirmLabel,
                  kind: SadafButtonKind.text,
                  onTap: onConfirm,
                ),
              if (onSkip != null)
                SadafButton(
                  label: 'بعداً انجام می‌دهم',
                  kind: SadafButtonKind.text,
                  onTap: onSkip,
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _refreshFoundBanks(int scanned) async {
    if (scanned == _lastTagScan) return;
    _lastTagScan = scanned;
    final rows = await widget.database.select(widget.database.smsSenders).get();
    if (!mounted) return;
    final banks = {
      for (final r in rows)
        if (r.bank.isNotEmpty && r.bank != 'unknown') bankDisplayName(r.bank),
    };
    if (banks.length != _foundBanks.length) {
      setState(() => _foundBanks.addAll(banks));
    }
  }

  Future<void> _runImport() async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _message = null;
      _foundBanks.clear();
      _lastTagScan = -1;
    });
    final status = _status ?? await _permissions.status();
    if (!status.supported) {
      // Windows: transactions arrive by sync from the phone.
      if (mounted) setState(() => _importing = false);
      await _finish();
      return;
    }
    try {
      final provider =
          widget.importProvider ??
          PlatformSmsInboxProvider(widget.smsPlatform ?? SmsPlatform());
      final result = await SmsImportService(widget.database, provider)
          .run(
            onProgress: (progress) {
              if (mounted) {
                setState(() => _importResult = progress);
                _refreshFoundBanks(progress.scanned);
              }
            },
          )
          .timeout(const Duration(minutes: 3));
      final review = await SenderApprovalService(widget.database).review();
      final pending = review[SenderStatus.pending] ?? const <SenderReview>[];
      if (!mounted) return;
      setState(() {
        _importResult = result;
        _pendingSenders = pending;
        _importing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _message =
            'خواندن پیامک‌ها انجام نشد؛ دسترسی پیامک را بررسی '
            'کنید و دوباره تلاش کنید.';
      });
    }
  }

  Widget _bankTags() => Wrap(
    alignment: WrapAlignment.center,
    spacing: SadafSpace.s2,
    runSpacing: SadafSpace.s2,
    children: [
      for (final bank in _foundBanks)
        TweenAnimationBuilder<double>(
          key: ValueKey('found-$bank'),
          tween: Tween(begin: 0.6, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : SadafMotionToken.slow,
          curve: SadafMotionToken.easePop,
          builder: (_, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: SadafTag(label: bank),
        ),
    ],
  );

  Widget _smsStep() {
    final result = _importResult;
    final fraction = result?.fraction;
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        SadafSpace.s5,
        SadafSpace.s2,
        SadafSpace.s5,
        SadafSpace.s8,
      ),
      children: [
        if (_importing) ...[
          const Center(child: SadafEmblem()),
          const SizedBox(height: SadafSpace.s5),
          Text(
            'در حال خواندن پیامک‌ها…',
            textAlign: TextAlign.center,
            style: SadafType.style(
              SadafType.title,
              FontWeight.w700,
              color: SadafColor.ink,
            ),
          ),
          if (fraction != null) ...[
            const SizedBox(height: SadafSpace.s3),
            Text(
              '${toPersianDigits('${(fraction * 100).round()}')}٪',
              textAlign: TextAlign.center,
              style: SadafType.style(
                SadafType.hero,
                FontWeight.w800,
                color: SadafColor.ink,
              ),
            ),
          ],
          const SizedBox(height: SadafSpace.s4),
          // SMS scan motion (MOTION #11): bar glides 380 ms to
          // each real fraction; instant under reduce motion.
          ClipRRect(
            borderRadius: BorderRadius.circular(SadafRadius.pill),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: fraction ?? 0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : SadafMotionToken.slow,
              builder: (context, value, _) => LinearProgressIndicator(
                value: fraction == null ? null : value,
                minHeight: 6,
                color: SadafColor.accent,
                backgroundColor: SadafColor.track,
              ),
            ),
          ),
          const SizedBox(height: SadafSpace.s3),
          Text(
            result == null
                ? 'پیامک‌های بانکی سه ماه اخیر خوانده می‌شوند تا '
                      'حساب‌ها و تراکنش‌ها ساخته شوند. متن پیامک از '
                      'گوشی بیرون نمی‌رود.'
                : result.total == null
                ? 'تا اینجا ${toPersianDigits('${result.scanned}')} '
                      'پیامک بررسی شد'
                : 'تا اینجا ${toPersianDigits('${result.scanned}')} از '
                      '${toPersianDigits('${result.total}')} پیامک بررسی شد',
            textAlign: TextAlign.center,
            style: SadafType.style(
              SadafType.body,
              FontWeight.w500,
              color: SadafColor.ink2,
            ),
          ),
          if (_foundBanks.isNotEmpty) ...[
            const SizedBox(height: SadafSpace.s4),
            _bankTags(),
          ],
          const SizedBox(height: SadafSpace.s5),
          SadafButton(
            label: 'فعلاً رد کردن و ورود به لاکت',
            kind: SadafButtonKind.text,
            onTap: _finish,
          ),
        ] else if (result != null) ...[
          Text(
            '${toPersianDigits('${result.scanned}')} پیامک بررسی شد؛ '
            '${toPersianDigits('${result.imported}')} تراکنش ثبت شد.',
            style: SadafType.style(
              SadafType.title,
              FontWeight.w700,
              color: SadafColor.ink,
            ),
          ),
          if (_pendingSenders.isNotEmpty) ...[
            const SizedBox(height: SadafSpace.s2),
            Text(
              '${toPersianDigits('${_pendingSenders.length}')} '
              'فرستنده بانکی پیدا شد. برای اینکه تراکنش‌هایشان '
              'ثبت شود، هر کدام را که می‌شناسید تأیید کنید:',
              style: SadafType.style(
                SadafType.body,
                FontWeight.w500,
                color: SadafColor.ink2,
              ),
            ),
          ] else if (result.scanned == 0) ...[
            const SizedBox(height: SadafSpace.s2),
            Text(
              'پیامک بانکی در سه ماه اخیر پیدا نشد. وقتی پیامک '
              'بانک برسد، فرستنده‌اش برای تأیید اینجا و در '
              'بخش حساب‌ها نشان داده می‌شود.',
              style: SadafType.style(
                SadafType.body,
                FontWeight.w500,
                color: SadafColor.ink2,
              ),
            ),
          ],
          if (_foundBanks.isNotEmpty) ...[
            const SizedBox(height: SadafSpace.s4),
            _bankTags(),
          ],
          for (final sender in _pendingSenders) ...[
            const SizedBox(height: SadafSpace.s3),
            Container(
              padding: const EdgeInsets.all(SadafSpace.s4),
              decoration: BoxDecoration(
                color: SadafColor.surface,
                borderRadius: BorderRadius.circular(SadafRadius.lg),
                border: Border.all(color: SadafColor.edge),
                boxShadow: const [SadafShadow.surface],
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: SadafSize.icoBox,
                    height: SadafSize.icoBox,
                    decoration: BoxDecoration(
                      color: SadafColor.accentSoft,
                      borderRadius: BorderRadius.circular(SadafRadius.md),
                    ),
                    child: const Icon(
                      Icons.sms_outlined,
                      size: SadafSize.icon,
                      color: SadafColor.accentText,
                    ),
                  ),
                  const SizedBox(width: SadafSpace.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bankDisplayName(sender.sender.bank),
                          style: SadafType.style(
                            SadafType.title,
                            FontWeight.w700,
                            color: SadafColor.ink,
                          ),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            sender.sender.senderId,
                            style: SadafType.style(
                              SadafType.sm,
                              FontWeight.w500,
                              color: SadafColor.ink2,
                            ),
                          ),
                        ),
                        Text(
                          senderReviewDetails(sender),
                          style: SadafType.style(
                            SadafType.sm,
                            FontWeight.w500,
                            color: SadafColor.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: SadafSpace.s2),
                  SizedBox(
                    width: 96,
                    child: SadafButton(
                      label: 'تأیید',
                      onTap: () async {
                        await SenderApprovalService(widget.database)
                            .approve(sender.sender.senderId);
                        if (!mounted) return;
                        setState(
                          () => _pendingSenders = [
                            for (final s in _pendingSenders)
                              if (s.sender.senderId != sender.sender.senderId)
                                s,
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: SadafSpace.s5),
          SadafButton(label: 'ورود به لاکت', onTap: _finish),
          SadafButton(
            label: 'دیدن همه فرستنده‌های پیامک',
            kind: SadafButtonKind.text,
            onTap: () => Navigator.of(context).push(
              SadafPageRoute<void>(
                builder: (_) => SmsSendersPage(database: widget.database),
              ),
            ),
          ),
        ],
        if (!_importing && result == null && _message == null) ...[
          const Center(child: SadafEmblem()),
          const SizedBox(height: SadafSpace.s5),
          Text(
            'برای شناسایی حساب‌ها، پیامک‌های بانکی سه ماه اخیر '
            'خوانده می‌شوند.',
            textAlign: TextAlign.center,
            style: SadafType.style(
              SadafType.body,
              FontWeight.w500,
              color: SadafColor.ink2,
            ),
          ),
          const SizedBox(height: SadafSpace.s2),
          Text(
            'پیامک‌های بانکی سه ماه اخیر خوانده می‌شوند تا حساب‌ها '
            'و تراکنش‌ها ساخته شوند. متن پیامک از گوشی بیرون نمی‌رود.',
            textAlign: TextAlign.center,
            style: SadafType.style(
              SadafType.body,
              FontWeight.w500,
              color: SadafColor.ink2,
            ),
          ),
          const SizedBox(height: SadafSpace.s5),
          SadafButton(label: 'شروع شناسایی پیامک‌ها', onTap: _runImport),
          SadafButton(
            label: 'فعلاً رد کردن و ورود به لاکت',
            kind: SadafButtonKind.text,
            onTap: _finish,
          ),
        ],
        if (_message != null && !_importing) ...[
          const SizedBox(height: SadafSpace.s3),
          Semantics(
            liveRegion: true,
            child: SadafBanner(
              text: _message!,
              icon: Icons.error_outline,
              tone: SadafTone.neg,
            ),
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: 'تلاش دوباره',
            kind: SadafButtonKind.secondary,
            onTap: _runImport,
          ),
          SadafButton(
            label: 'فعلاً رد کردن و ورود به لاکت',
            kind: SadafButtonKind.text,
            onTap: _finish,
          ),
        ],
      ],
    );
  }
}

/// Whether onboarding already finished on this device.
Future<bool> onboardingDone(LocketDatabase database) async {
  final row = await (database.select(
    database.appMeta,
  )..where((t) => t.key.equals('onboarding.done.v1'))).getSingleOrNull();
  return row?.value == 'true';
}
