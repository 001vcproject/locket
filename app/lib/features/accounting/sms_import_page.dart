/// SMS import (C10), Sadaf Phase 2 Stage 5 (R-092).
///
/// Explanation, start, running scan (real count, percent, bar
/// width 380ms, bank tags pop as found — MOTION.md #11), result
/// counts. Import logic is untouched: approved senders become
/// transactions, unknown senders wait for approval, raw SMS
/// never persists or leaves the phone.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/surfaces.dart';
import '../../design/tokens.dart';
import 'sender_approval.dart' show bankDisplayName;
import 'sms_import.dart';
import 'sms_inbox.dart';

class SmsImportPage extends StatefulWidget {
  const SmsImportPage({super.key, this.database, this.provider, this.platform});

  final LocketDatabase? database;

  /// Injectable for tests.
  final SmsInboxProvider? provider;

  /// Injectable for tests; defaults to the real platform check.
  final SmsPlatform? platform;

  @override
  State<SmsImportPage> createState() => _SmsImportPageState();
}

class _SmsImportPageState extends State<SmsImportPage> {
  SmsImportResult? _progress;
  SmsImportResult? _result;
  SmsImportCancel? _cancel;
  bool _running = false;
  bool? _granted;

  /// Banks found so far during the scan (tags pop in).
  final _foundBanks = <String>{};
  int _lastTagScan = -1;

  bool get _supported =>
      widget.platform?.isSupported ??
      (widget.provider != null || SmsPlatform().isSupported);

  @override
  void initState() {
    super.initState();
    (widget.platform ?? SmsPlatform()).hasPermission().then((granted) {
      if (mounted) setState(() => _granted = granted);
    });
  }

  Future<void> _refreshFoundBanks(int scanned) async {
    final db = widget.database;
    if (db == null || scanned == _lastTagScan) return;
    _lastTagScan = scanned;
    final rows = await db.select(db.smsSenders).get();
    if (!mounted) return;
    final banks = {
      for (final r in rows)
        if (r.bank.isNotEmpty && r.bank != 'unknown') bankDisplayName(r.bank),
    };
    if (banks.length != _foundBanks.length) {
      setState(() => _foundBanks.addAll(banks));
    }
  }

  Future<void> _start() async {
    final db = widget.database;
    if (db == null || _running) return;
    final cancel = SmsImportCancel();
    setState(() {
      _running = true;
      _cancel = cancel;
      _result = null;
      _progress = const SmsImportResult();
      _foundBanks.clear();
      _lastTagScan = -1;
    });
    final service = SmsImportService(
      db,
      widget.provider ?? PlatformSmsInboxProvider(),
    );
    final result = await service.run(
      cancel: cancel,
      onProgress: (progress) {
        if (mounted) {
          setState(() => _progress = progress);
          _refreshFoundBanks(progress.scanned);
        }
      },
    );
    if (!mounted) return;
    setState(() {
      _running = false;
      _result = result;
      _progress = result;
    });
    await _refreshFoundBanks(result.scanned + 1);
    if (!result.cancelled && mounted) {
      SadafHaptic.success();
      showSadafSuccess(context, label: 'انجام شد');
    }
  }

  @override
  Widget build(BuildContext context) {
    final counts = _result ?? _progress;
    return SadafPage(
      title: 'وارد کردن پیامک‌های بانکی',
      children: [
        Text(
          'پیامک‌های سه ماه اخیر',
          style: sadafText(SadafType.title, FontWeight.w800),
        ),
        const SizedBox(height: SadafSpace.s2),
        Text(
          'لاکت پیامک‌های بانکی سه ماه اخیر گوشی را بررسی می‌کند. '
          'فرستنده‌های تأییدشده به تراکنش تبدیل می‌شوند و '
          'فرستنده‌های تازه برای تأیید شما می‌آیند؛ تا تأیید '
          'نکنید تراکنشی ساخته نمی‌شود. متن خام پیامک ذخیره '
          'نمی‌شود و از گوشی خارج نمی‌شود. وارد کردن دوباره '
          'بی‌خطر است؛ پیامک‌های تکراری دوباره ثبت نمی‌شوند.',
          style: sadafText(SadafType.body, FontWeight.w500, SadafColor.ink2),
        ),
        const SizedBox(height: SadafSpace.s5),
        if (!_supported)
          const SadafBanner(
            text:
                'وارد کردن پیامک فقط روی گوشی اندروید ممکن است. '
                'در ویندوز تراکنش‌ها از راه همگام‌سازی می‌رسند.',
            icon: Icons.phone_android_outlined,
          )
        else if (widget.database == null)
          const SadafBanner(
            text: 'وارد کردن پیامک فقط روی گوشی اندروید ممکن است',
            icon: Icons.phone_android_outlined,
          )
        else if (_granted == false && !smsTrackingSetting.value)
          const SadafBanner(
            text: 'اول از «پیامک‌های بانکی» اجازه خواندن پیامک را بدهید',
            icon: Icons.warning_amber_outlined,
            tone: SadafTone.warn,
          )
        else if (_running) ...[
          _scanCard(counts),
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: 'لغو وارد کردن',
            kind: SadafButtonKind.secondary,
            onTap: () => _cancel?.cancel(),
          ),
        ] else
          SadafButton(
            label: _result == null
                ? 'شروع وارد کردن سه ماه اخیر'
                : 'وارد کردن دوباره',
            icon: Icons.download_outlined,
            onTap: _start,
          ),
        if (!_running && counts != null && _result != null) ...[
          const SizedBox(height: SadafSpace.s5),
          SadafBanner(
            text: counts.cancelled
                ? 'وارد کردن لغو شد؛ ادامه‌اش با اجرای دوباره ممکن است'
                : 'وارد کردن تمام شد',
            icon: counts.cancelled
                ? Icons.warning_amber_outlined
                : Icons.check_circle_outline,
            tone: counts.cancelled ? SadafTone.warn : SadafTone.pos,
          ),
          const SizedBox(height: SadafSpace.s4),
          if (_foundBanks.isNotEmpty) ...[
            _bankTags(),
            const SizedBox(height: SadafSpace.s4),
          ],
          SadafFactList(
            facts: [
              ('پیامک بررسی‌شده', faNum(counts.scanned)),
              ('تراکنش ثبت‌شده', faNum(counts.imported)),
              ('تکراری ردشده', faNum(counts.duplicates)),
              ('فرستنده تازه برای تأیید', faNum(counts.newPendingSenders)),
              ('در انتظار تأیید فرستنده', faNum(counts.pendingItems)),
              ('خوانده‌نشده در بازبینی', faNum(counts.unparsed)),
              ('فرستنده ردشده', faNum(counts.rejectedSkipped)),
            ],
          ),
          if (counts.newPendingSenders > 0) ...[
            const SizedBox(height: SadafSpace.s3),
            Text(
              'فرستنده‌های تازه را در «فرستنده‌های پیامک» تأیید کنید '
              'تا تراکنش‌هایشان ثبت شود',
              style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
            ),
          ],
        ],
      ],
    );
  }

  Widget _bankTags() => Wrap(
    spacing: SadafSpace.s2,
    runSpacing: SadafSpace.s2,
    children: [
      for (final bank in _foundBanks)
        TweenAnimationBuilder<double>(
          key: ValueKey('found-$bank'),
          tween: Tween(begin: 0.6, end: 1),
          duration: sadafDuration(context, const Duration(milliseconds: 380)),
          curve: SadafMotionToken.easePop,
          builder: (_, scale, child) =>
              Transform.scale(scale: scale, child: child),
          child: SadafTag(label: bank),
        ),
    ],
  );

  Widget _scanCard(SmsImportResult? counts) {
    final scanned = counts?.scanned ?? 0;
    final total = counts?.total;
    final fraction = counts?.fraction;
    return Container(
      padding: const EdgeInsets.all(SadafSpace.s5),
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
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  'در حال بررسی پیامک‌ها',
                  style: sadafText(SadafType.body, FontWeight.w700),
                ),
              ),
              Text(
                faNum(scanned),
                style: sadafText(SadafType.num, FontWeight.w800),
              ),
            ],
          ),
          Text(
            total == null
                ? 'پیامک بررسی‌شده'
                : 'پیامک بررسی‌شده از ${faNum(total)}'
                      '${fraction == null ? '' : ' · ${faNum((fraction * 100).round())}٪'}',
            style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s3),
          ClipRRect(
            borderRadius: BorderRadius.circular(SadafRadius.pill),
            child: Stack(
              children: [
                Container(height: 8, color: SadafColor.line),
                AnimatedFractionallySizedBox(
                  duration: sadafDuration(
                    context,
                    const Duration(milliseconds: 380),
                  ),
                  curve: Curves.easeOutCubic,
                  widthFactor: (fraction ?? 0.08).clamp(0.02, 1),
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(height: 8, color: SadafColor.accent),
                ),
              ],
            ),
          ),
          if (_foundBanks.isNotEmpty) ...[
            const SizedBox(height: SadafSpace.s4),
            _bankTags(),
          ],
        ],
      ),
    );
  }
}
