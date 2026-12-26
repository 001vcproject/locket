/// SMS tracking permission (C11), Sadaf Phase 2 Stage 5
/// (R-092). Explanation and permission button per SCREENS.md;
/// the Android SMS permission is requested only here, after a
/// plain Persian explanation and an explicit tap.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/tokens.dart';
import '../onboarding/permissions.dart';
import 'sms_inbox.dart';

class SmsTrackingPage extends StatefulWidget {
  const SmsTrackingPage({super.key, this.platform});

  /// Injectable for tests.
  final SmsPlatform? platform;

  @override
  State<SmsTrackingPage> createState() => _SmsTrackingPageState();
}

class _SmsTrackingPageState extends State<SmsTrackingPage> {
  late final SmsPlatform _platform = widget.platform ?? SmsPlatform();
  bool? _granted;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _platform.hasPermission().then((granted) {
      if (mounted) setState(() => _granted = granted);
    });
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    final granted = await _platform.requestPermission();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _granted = granted;
    });
    if (granted) {
      smsTrackingSetting.value = true;
      await MethodChannelPermissions().setPersistentNotification(true);
      await _platform.setReceiverPrefs(
        trackingEnabled: true,
        silentNotifications: silentNotificationsSetting.value,
      );
    }
  }

  Future<void> _disable() async {
    smsTrackingSetting.value = false;
    await MethodChannelPermissions().setPersistentNotification(false);
    await _platform.setReceiverPrefs(
      trackingEnabled: false,
      silentNotifications: silentNotificationsSetting.value,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enabled = smsTrackingSetting.value && (_granted ?? false);
    return SadafPage(
      title: 'پیامک‌های بانکی',
      children: [
        Text(
          'لاکت تراکنش‌ها را از پیامک بانک می‌خواند',
          style: sadafText(SadafType.title, FontWeight.w800),
        ),
        const SizedBox(height: SadafSpace.s2),
        Text(
          'برای اینکه موجودی و تراکنش‌ها خودکار ثبت شوند، لاکت به '
          'اجازه خواندن پیامک نیاز دارد. پیامک‌ها فقط روی همین '
          'گوشی پردازش می‌شوند؛ متن خام پیامک هیچ‌وقت از گوشی '
          'خارج نمی‌شود و رمز یکبارمصرف هم ذخیره نمی‌شود. هر '
          'فرستنده تازه اول برای تأیید شما می‌آید و تا تأیید '
          'نکنید تراکنشی ساخته نمی‌شود.',
          style: sadafText(SadafType.body, FontWeight.w500, SadafColor.ink2),
        ),
        const SizedBox(height: SadafSpace.s5),
        if (!_platform.isSupported)
          const SadafBanner(
            text:
                'خواندن پیامک بانکی فقط روی گوشی اندروید ممکن است. '
                'در ویندوز تراکنش‌ها از راه همگام‌سازی می‌رسند و '
                'متن خام پیامک هیچ‌وقت از گوشی خارج نمی‌شود.',
            icon: Icons.phone_android_outlined,
          )
        else if (enabled) ...[
          const SadafBanner(
            text: 'پیگیری پیامک بانکی روشن است',
            icon: Icons.check_circle_outline,
            tone: SadafTone.pos,
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: 'خاموش کردن پیگیری پیامک',
            kind: SadafButtonKind.secondary,
            onTap: _busy ? null : _disable,
          ),
        ] else ...[
          if (_granted == false && smsTrackingSetting.value) ...[
            const SadafBanner(
              text: 'اجازه پیامک داده نشده است؛ بدون آن تراکنشی ثبت نمی‌شود',
              icon: Icons.warning_amber_outlined,
              tone: SadafTone.warn,
            ),
            const SizedBox(height: SadafSpace.s4),
          ],
          SadafButton(
            label: _busy ? 'در حال درخواست اجازه' : 'روشن کردن و دادن اجازه',
            loading: _busy,
            onTap: _busy ? null : _enable,
          ),
        ],
      ],
    );
  }
}
