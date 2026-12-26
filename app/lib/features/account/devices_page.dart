import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../design/components.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/tokens.dart';
import 'auth_service.dart';
import 'device_service.dart';
import 'sync_crypto.dart';
import 'sync_key_service.dart';

/// Devices and sessions (step 8.5, R-019, R-020): every signed-in
/// device, rename, revoke another device, sign out everywhere.
/// Revoking stops that device's sync server-side (D-022); its
/// local data and per-device PIN stay untouched, and signing in
/// again with the account password is the way back.
class DevicesPage extends StatelessWidget {
  const DevicesPage({
    super.key,
    this.service,
    this.database,
    this.devices,
    this.syncKeys,
    this.onSignedOutEverywhere,
  });

  final AuthService? service;
  final LocketDatabase? database;
  final DeviceService? devices;
  final SyncKeyService? syncKeys;
  final VoidCallback? onSignedOutEverywhere;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SadafAmbient(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                children: [
                  SadafHeader(
                    title: 'دستگاه‌ها و نشست‌ها',
                    onBack: Navigator.of(context).canPop()
                        ? () => Navigator.of(context).maybePop()
                        : null,
                  ),
                  const SizedBox(height: SadafSpace.s3),
                  DevicesSection(
                    service: service,
                    database: database,
                    devices: devices,
                    syncKeys: syncKeys,
                    onSignedOutEverywhere: onSignedOutEverywhere,
                    onOpenAccount: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The devices list as a section, embedded in the account page
/// and shown standalone from More/Settings.
class DevicesSection extends StatefulWidget {
  const DevicesSection({
    super.key,
    this.service,
    this.database,
    this.devices,
    this.syncKeys,
    this.onSignedOutEverywhere,
    this.onOpenAccount,
  });

  final AuthService? service;
  final LocketDatabase? database;
  final DeviceService? devices;
  final SyncKeyService? syncKeys;

  /// Called after sign-out-everywhere so the account page can
  /// fall back to its sign-in form.
  final VoidCallback? onSignedOutEverywhere;

  /// Opens the account page from the signed-out state (S11).
  final VoidCallback? onOpenAccount;

  @override
  State<DevicesSection> createState() => _DevicesSectionState();
}

class _DevicesSectionState extends State<DevicesSection> {
  late final AuthService _service = widget.service ?? AuthService();
  late final DeviceService _devices =
      widget.devices ??
      DeviceService(auth: _service, database: widget.database);
  late final SyncKeyService _keys =
      widget.syncKeys ??
      SyncKeyService(auth: _service, database: widget.database);

  AuthSession? _session;
  SyncDataKey? _dataKey;
  List<DeviceInfo>? _list;
  bool _loading = true;
  bool _loadFailed = false;
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    AuthSession? session;
    try {
      session = await _service.restoreSession();
    } catch (_) {
      session = null;
    }
    if (session == null) {
      if (mounted) {
        setState(() {
          _session = null;
          _loading = false;
        });
      }
      return;
    }
    SyncDataKey? dataKey;
    try {
      dataKey = await _keys.cachedKey(session.userId);
      await _devices.ensureRegistered(session, dataKey: dataKey);
      final list = await _devices.list(session, dataKey: dataKey);
      if (!mounted) return;
      setState(() {
        _session = session;
        _dataKey = dataKey;
        _list = list;
        _loading = false;
        _loadFailed = false;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _session = session;
        _dataKey = dataKey;
        _loading = false;
        _loadFailed = true;
        _message = e.failure == AuthFailure.deviceRevoked
            ? 'این دستگاه از حساب حذف شده است و دیگر همگام نمی‌شود. '
                  'برای ادامه دوباره با رمز حسابتان وارد شوید.'
            : 'فهرست دستگاه‌ها خوانده نشد؛ اینترنت را بررسی کنید و '
                  'دوباره تلاش کنید.';
        _messageIsError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _session = session;
        _dataKey = dataKey;
        _loading = false;
        _loadFailed = true;
        _message =
            'فهرست دستگاه‌ها خوانده نشد؛ اینترنت را بررسی کنید و '
            'دوباره تلاش کنید.';
        _messageIsError = true;
      });
    }
  }

  void _setMessage(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  String _jalaliStamp(DateTime utc) {
    final tehran = utc.toUtc().add(const Duration(hours: 3, minutes: 30));
    final jalali = jalaliFromGregorian(tehran);
    final hh = tehran.hour.toString().padLeft(2, '0');
    final mm = tehran.minute.toString().padLeft(2, '0');
    return '${toPersianDigits('${jalali.year}/${jalali.month}/${jalali.day}')}'
        '، ${toPersianDigits('$hh:$mm')} (به وقت تهران)';
  }

  IconData _platformIcon(String platform) => switch (platform) {
    'android' => Icons.smartphone_outlined,
    'windows' => Icons.computer_outlined,
    _ => Icons.devices_other_outlined,
  };

  /// Confirm sheet (S12): never a dialog.
  Future<bool> _confirmSheet({
    required String title,
    required String text,
    required String confirmLabel,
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
            Text(
              title,
              style: SadafType.style(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s3),
            Text(
              text,
              style: SadafType.style(
                SadafType.body,
                FontWeight.w500,
                color: SadafColor.ink2,
              ),
            ),
            const SizedBox(height: SadafSpace.s5),
            SadafButton(
              label: confirmLabel,
              kind: SadafButtonKind.danger,
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: SadafSpace.s2),
            SadafButton(
              label: 'انصراف',
              kind: SadafButtonKind.text,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
    return result ?? false;
  }

  Future<void> _rename(DeviceInfo device) async {
    final session = _session;
    final dataKey = _dataKey;
    if (session == null) return;
    if (dataKey == null) {
      _setMessage(
        'برای تغییر نام، اول رمزنگاری همگام‌سازی را روی همین دستگاه '
        'باز کنید؛ نام دستگاه رمزنگاری‌شده نگه داشته می‌شود.',
        error: true,
      );
      return;
    }
    final controller = TextEditingController(text: device.displayName);
    final label = await showSadafSheet<String>(
      context,
      semanticLabel: 'نام دستگاه',
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'نام دستگاه',
              style: SadafType.style(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafField(
              label: 'نام تازه',
              controller: controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafButton(
              label: 'ذخیره',
              onTap: () => Navigator.of(context).pop(controller.text.trim()),
            ),
            const SizedBox(height: SadafSpace.s2),
            SadafButton(
              label: 'انصراف',
              kind: SadafButtonKind.text,
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (label == null) return;
    if (label.isEmpty) {
      _setMessage('نام دستگاه نمی‌تواند خالی باشد.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await _devices.rename(session, device, label, dataKey);
      _setMessage('نام دستگاه عوض شد.');
      await _load();
    } catch (_) {
      _setMessage('نام دستگاه عوض نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(DeviceInfo device) async {
    final session = _session;
    if (session == null || device.isCurrent || device.isRevoked) return;
    final confirmed = await _confirmSheet(
      title: 'حذف «${device.displayName}»؟',
      text:
          'آخرین فعالیت: ${_jalaliStamp(device.lastSeenAt)}\n'
          'همگام‌سازی این دستگاه همان لحظه روی سرور قطع می‌شود؛ '
          'تغییراتی که هنوز از آن دستگاه فرستاده نشده‌اند نمی‌رسند. '
          'داده‌های روی خودش سر جایشان می‌مانند و اگر دوباره با رمز '
          'حساب وارد شود، برمی‌گردد.',
      confirmLabel: 'حذف دستگاه',
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await _devices.revoke(session, device);
      _setMessage('«${device.displayName}» حذف شد و دیگر همگام نمی‌شود.');
      await _load();
    } catch (_) {
      _setMessage('حذف دستگاه انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutEverywhere() async {
    final session = _session;
    if (session == null) return;
    final confirmed = await _confirmSheet(
      title: 'خروج از همه دستگاه‌ها؟',
      text:
          'همه دستگاه‌ها، از جمله همین دستگاه، از حساب بیرون '
          'می‌افتند و همگام‌سازی‌شان قطع می‌شود. داده‌های روی هر '
          'دستگاه سر جایشان می‌مانند.',
      confirmLabel: 'خروج از همه',
    );
    if (!confirmed) return;
    setState(() => _busy = true);
    try {
      await _devices.signOutEverywhere(session);
      await _keys.clearCachedKey(session.userId);
      if (!mounted) return;
      setState(() {
        _session = null;
        _list = null;
        _dataKey = null;
        _busy = false;
      });
      _setMessage('از همه دستگاه‌ها خارج شدید.');
      widget.onSignedOutEverywhere?.call();
    } on AuthException catch (e) {
      _setMessage(
        e.failure == AuthFailure.offline
            ? 'اینترنت نیست؛ خروج از همه دستگاه‌ها نیاز به اتصال دارد.'
            : 'خروج از همه دستگاه‌ها کامل انجام نشد؛ فهرست تازه '
                  'خوانده شد، وضعیت دستگاه‌ها را ببینید و دوباره '
                  'تلاش کنید.',
        error: true,
      );
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Sadaf UI (S11-S12, R-092 Stage 9). Logic above is
  // untouched; this section is appearance only. ----

  TextStyle _title() => SadafType.style(SadafType.title, FontWeight.w800);

  TextStyle _body([Color color = SadafColor.ink2]) =>
      SadafType.style(SadafType.body, FontWeight.w500, color: color);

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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 24),
        child: SadafSkeleton(bars: 4),
      );
    }
    if (_session == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SadafBanner(
            text:
                'برای دیدن دستگاه‌های واردشده، اول از صفحه حساب کاربری '
                'وارد حسابتان شوید.',
            icon: Icons.person_outline,
          ),
          if (_messageBanner() case final banner?) ...[
            const SizedBox(height: SadafSpace.s4),
            banner,
          ],
          if (widget.onOpenAccount != null) ...[
            const SizedBox(height: SadafSpace.s4),
            SadafButton(
              label: 'حساب کاربری',
              kind: SadafButtonKind.secondary,
              onTap: widget.onOpenAccount,
            ),
          ],
        ],
      );
    }
    final devices = _list ?? const <DeviceInfo>[];
    final removed = _loadFailed && (_message?.contains('حذف شده است') ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'حذف یک دستگاه، همگام‌سازی‌اش را همان لحظه روی سرور '
          'قطع می‌کند؛ رمز قفل هر دستگاه فقط روی خودش می‌ماند.',
          style: _body(),
        ),
        const SizedBox(height: SadafSpace.s4),
        if (_messageBanner() case final banner?) ...[
          banner,
          const SizedBox(height: SadafSpace.s4),
        ],
        if (_loadFailed) ...[
          if (!removed) ...[
            if (_message == null)
              const SadafBanner(
                text:
                    'فهرست دستگاه‌ها خوانده نشد؛ اینترنت را بررسی کنید و '
                    'دوباره تلاش کنید.',
                icon: Icons.cloud_off_outlined,
                tone: SadafTone.neg,
              ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'تلاش دوباره',
              kind: SadafButtonKind.secondary,
              icon: Icons.refresh_outlined,
              loading: _busy,
              onTap: _busy
                  ? null
                  : () {
                      setState(() => _loading = true);
                      _load();
                    },
            ),
          ],
        ] else if (devices.isEmpty)
          const SadafEmptyState(
            icon: Icons.devices_outlined,
            message: 'هنوز دستگاهی ثبت نشده است.',
          )
        else
          SadafList(
            children: [
              for (final device in devices)
                SadafRow(
                  title: device.isCurrent
                      ? '${device.displayName} (همین دستگاه)'
                      : device.displayName,
                  caption: device.isRevoked
                      ? 'حذف‌شده؛ دیگر همگام نمی‌شود'
                      : 'آخرین فعالیت: ${_jalaliStamp(device.lastSeenAt)}',
                  icon: _platformIcon(device.platform),
                  tone: device.isRevoked ? SadafTone.neg : SadafTone.normal,
                  trailing: device.isRevoked
                      ? null
                      : const SizedBox(
                          width: 20,
                          child: Icon(
                            Icons.more_vert,
                            size: 20,
                            color: SadafColor.ink2,
                          ),
                        ),
                  onTap: device.isRevoked || _busy
                      ? null
                      : () => _openDeviceMenu(device),
                ),
            ],
          ),
        const SizedBox(height: SadafSpace.s4),
        SadafButton(
          label: 'خروج از همه دستگاه‌ها',
          kind: SadafButtonKind.text,
          loading: _busy,
          onTap: _busy || _loadFailed ? null : _signOutEverywhere,
        ),
      ],
    );
  }

  /// Device menu sheet (S12).
  Future<void> _openDeviceMenu(DeviceInfo device) async {
    final action = await showSadafSheet<String>(
      context,
      semanticLabel: 'گزینه‌های ${device.displayName}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('گزینه‌های ${device.displayName}', style: _title()),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafList(
              children: [
                SadafRow(
                  title: 'تغییر نام',
                  icon: Icons.edit_outlined,
                  showChevron: true,
                  onTap: _dataKey == null
                      ? null
                      : () => Navigator.of(context).pop('rename'),
                ),
                if (!device.isCurrent)
                  SadafRow(
                    title: 'حذف این دستگاه',
                    icon: Icons.delete_outline,
                    tone: SadafTone.neg,
                    showChevron: true,
                    onTap: () => Navigator.of(context).pop('revoke'),
                  ),
              ],
            ),
            if (_dataKey == null) ...[
              const SizedBox(height: SadafSpace.s3),
              Text(
                'برای تغییر نام، اول رمزنگاری همگام‌سازی را روی همین '
                'دستگاه باز کنید؛ نام دستگاه رمزنگاری‌شده نگه داشته '
                'می‌شود.',
                style: _body(),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'rename') await _rename(device);
    if (action == 'revoke') await _revoke(device);
  }
}
