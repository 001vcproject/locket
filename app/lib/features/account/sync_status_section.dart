import 'package:material_ui/material_ui.dart';

import '../../core/jalali.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../design/components.dart';
import '../../design/tokens.dart';
import 'sync_engine.dart';

/// Sync status section (S05, R-092 Stage 9): Sadaf banner with
/// the honest state line(s) and the manual sync button. Display
/// only; the sync engine and its status are untouched.
class SadafSyncStatusSection extends StatelessWidget {
  const SadafSyncStatusSection({
    super.key,
    required this.busy,
    required this.onSyncNow,
    this.accountSwitch,
  });

  final bool busy;
  final VoidCallback onSyncNow;

  /// Merge/wipe choice shown instead of the sync button while
  /// the account-switch block is active (S09).
  final Widget? accountSwitch;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'وضعیت همگام‌سازی',
          style: SadafType.style(SadafType.title, FontWeight.w800),
        ),
        const SizedBox(height: SadafSpace.s3),
        ValueListenableBuilder<SyncStatus>(
          valueListenable: syncStatus,
          builder: (context, status, _) {
            final (text, tone, icon) = _describe(status);
            return Semantics(
              liveRegion: true,
              child: SadafBanner(text: text, tone: tone, icon: icon),
            );
          },
        ),
        const SizedBox(height: SadafSpace.s3),
        ValueListenableBuilder<SyncStatus>(
          valueListenable: syncStatus,
          builder: (context, status, _) {
            if (status.phase == SyncPhase.accountSwitchBlocked &&
                accountSwitch != null) {
              return accountSwitch!;
            }
            return SadafButton(
              label: 'همگام‌سازی همین حالا',
              kind: SadafButtonKind.secondary,
              icon: Icons.sync_outlined,
              loading: busy || status.phase == SyncPhase.syncing,
              onTap: busy ? null : onSyncNow,
            );
          },
        ),
      ],
    );
  }

  (String, SadafTone, IconData) _describe(SyncStatus status) {
    final lines = <String>[];
    var tone = SadafTone.pos;
    var icon = Icons.check_circle_outline;
    switch (status.phase) {
      case SyncPhase.syncing:
        lines.add('در حال همگام‌سازی…');
        tone = SadafTone.normal;
        icon = Icons.sync_outlined;
      case SyncPhase.offline:
        lines.add(
          'آفلاین هستید؛ تغییرات روی همین دستگاه نگه داشته '
          'می‌شوند و با برگشت اینترنت خودکار فرستاده می‌شوند.',
        );
        tone = SadafTone.warn;
        icon = Icons.cloud_off_outlined;
      case SyncPhase.waitingWifi:
        lines.add(
          'منتظر وای‌فای است؛ در تنظیمات گفته‌اید فقط با '
          'وای‌فای همگام شود.',
        );
        tone = SadafTone.warn;
        icon = Icons.wifi_outlined;
      case SyncPhase.error:
        lines.add(
          status.errorKind == SyncErrorKind.corrupted
              ? 'یک رکورد همگام‌شده خوانا نبود و رد شد؛ بقیه '
                    'داده‌ها سالم‌اند.'
              : 'همگام‌سازی این بار انجام نشد؛ کمی بعد خودکار '
                    'دوباره تلاش می‌شود.',
        );
        tone = SadafTone.neg;
        icon = Icons.error_outline;
      case SyncPhase.revoked:
        lines.add(
          'این دستگاه از حساب حذف شده است و دیگر همگام '
          'نمی‌شود؛ دوباره با رمز حسابتان وارد شوید.',
        );
        tone = SadafTone.neg;
        icon = Icons.error_outline;
      case SyncPhase.accountSwitchBlocked:
        lines.add(
          'روی این دستگاه داده‌های حساب قبلی هست و حساب '
          'تازه‌ای وارد شده است. برای اینکه داده‌ها اشتباهی '
          'به حساب تازه نروند، همگام‌سازی متوقف است.',
        );
        tone = SadafTone.warn;
        icon = Icons.warning_amber_outlined;
      case SyncPhase.idle:
      case SyncPhase.notSignedIn:
      case SyncPhase.locked:
        break;
    }
    if (status.unreadableCount > 0) {
      lines.add(
        '${toPersianDigits('${status.unreadableCount}')} رکورد '
        'خوانا نبود و رد شد؛ بقیه داده‌ها سالم‌اند.',
      );
      if (tone == SadafTone.pos) tone = SadafTone.warn;
      icon = Icons.warning_amber_outlined;
    }
    if (status.pendingCount > 0) {
      lines.add(
        '${toPersianDigits('${status.pendingCount}')} تغییر '
        'در صف فرستادن است.',
      );
      if (tone == SadafTone.pos) tone = SadafTone.normal;
      icon = Icons.schedule_outlined;
    } else if (status.phase == SyncPhase.idle && status.lastSyncAt != null) {
      lines.add('همه تغییرات فرستاده شده‌اند.');
    }
    final last = status.lastSyncAt;
    if (last != null) {
      final tehran = last.toUtc().add(const Duration(hours: 3, minutes: 30));
      final jalali = jalaliFromGregorian(tehran);
      final hh = tehran.hour.toString().padLeft(2, '0');
      final mm = tehran.minute.toString().padLeft(2, '0');
      lines.add(
        'آخرین همگام‌سازی موفق: '
        '${toPersianDigits('${jalali.year}/${jalali.month}/${jalali.day}')}'
        ' ساعت ${toPersianDigits('$hh:$mm')}',
      );
    }
    if (lines.isEmpty) {
      lines.add('هنوز همگام‌سازی‌ای انجام نشده است.');
      tone = SadafTone.normal;
      icon = Icons.schedule_outlined;
    }
    return (lines.join('\n'), tone, icon);
  }
}
