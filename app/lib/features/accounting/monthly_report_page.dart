/// Monthly report (C14), Sadaf Phase 2 Stage 5 (R-092).
///
/// Month switcher, income/expense/net tiles, daily chart,
/// category and account breakdowns, top merchants and the
/// separately-counted items, per SCREENS.md C14. Also reachable
/// as a page from Home. Totals are exact-Rial sums shown as
/// integer Toman; hidden amounts are dots and the chart
/// flattens so no shape leaks the money. Report logic untouched.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/tokens.dart';
import 'monthly_report.dart';

class MonthlyReportPage extends StatelessWidget {
  const MonthlyReportPage({super.key, this.database, this.initialMonth});

  final LocketDatabase? database;
  final ReportMonth? initialMonth;

  @override
  Widget build(BuildContext context) => SadafPage(
    title: 'گزارش ماهانه',
    caption: 'بر اساس ماه شمسی و ساعت تهران',
    children: [
      MonthlyReportView(database: database, initialMonth: initialMonth),
    ],
  );
}

/// Embeddable report used by the Accounts «گزارش» segment.
class MonthlyReportView extends StatefulWidget {
  const MonthlyReportView({super.key, this.database, this.initialMonth});

  final LocketDatabase? database;
  final ReportMonth? initialMonth;

  @override
  State<MonthlyReportView> createState() => _MonthlyReportViewState();
}

class _MonthlyReportViewState extends State<MonthlyReportView> {
  late ReportMonth _month;
  MonthlyReport? _report;

  @override
  void initState() {
    super.initState();
    _month = widget.initialMonth ?? ReportMonth.current();
    _load();
  }

  Future<void> _load() async {
    final db = widget.database;
    if (db == null) return;
    final report = await MonthlyReportService(db).load(_month);
    if (mounted && report.month == _month) {
      setState(() => _report = report);
    }
  }

  void _move(ReportMonth month) {
    setState(() {
      _month = month;
      _report = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final canNext =
        _month != ReportMonth.current() &&
        !_month.isAfter(ReportMonth.current());
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _monthPicker(canNext: canNext),
          const SizedBox(height: SadafSpace.s1),
          Center(
            child: Text(
              'بر اساس ماه شمسی و ساعت تهران',
              style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
            ),
          ),
          const SizedBox(height: SadafSpace.s4),
          if (widget.database == null)
            const SadafEmptyState(
              icon: Icons.lock_outline,
              message: 'برای دیدن گزارش، اول قفل برنامه را باز کنید.',
            )
          else if (report == null)
            const SadafSkeleton(bars: 4, barHeight: 92)
          else if (report.isEmpty)
            SadafEmptyState(
              icon: Icons.bar_chart_outlined,
              message:
                  'در ${_month.label} تراکنشی ثبت نشده است. '
                  'با تأیید فرستنده‌های بانکی، گزارش این ماه '
                  'اینجا ساخته می‌شود.',
            )
          else
            ..._sections(report, hidden),
        ],
      ),
    );
  }

  Widget _monthPicker({required bool canNext}) => Row(
    children: [
      SadafIconButton(
        key: const ValueKey('report-prev-month'),
        icon: Icons.chevron_left,
        label: 'ماه قبل',
        glass: true,
        onTap: () => _move(_month.previous),
      ),
      Expanded(
        child: Text(
          _month.label,
          textAlign: TextAlign.center,
          style: sadafText(SadafType.title, FontWeight.w800),
        ),
      ),
      SadafIconButton(
        key: const ValueKey('report-next-month'),
        icon: Icons.chevron_right,
        label: 'ماه بعد',
        glass: true,
        onTap: canNext ? () => _move(_month.next) : null,
      ),
    ],
  );

  List<Widget> _sections(MonthlyReport report, bool hidden) => [
    SadafFlowTiles(
      hidden: hidden,
      tiles: [
        ('درآمد', formatToman(report.incomeRial)),
        ('هزینه', formatToman(report.expenseRial)),
        ('مانده ماه', formatToman(report.netRial, showPlus: true)),
      ],
    ),
    const SizedBox(height: SadafSpace.s2),
    Text(
      '${faNum(report.transactionCount)} تراکنش در این ماه',
      style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
    ),
    if (_changeTags(report).isNotEmpty) ...[
      const SizedBox(height: SadafSpace.s2),
      Wrap(
        spacing: SadafSpace.s2,
        runSpacing: SadafSpace.s2,
        children: _changeTags(report),
      ),
    ],
    const SadafSectionTitle('روند روزانه'),
    _dailyCard(report, hidden),
    if (report.expenseCategories.isNotEmpty) ...[
      const SadafSectionTitle('هزینه‌ها به تفکیک دسته'),
      _categoryCard(report.expenseCategories, hidden, SadafColor.accent),
    ],
    if (report.incomeCategories.isNotEmpty) ...[
      const SadafSectionTitle('درآمدها به تفکیک دسته'),
      _categoryCard(report.incomeCategories, hidden, SadafColor.pos),
    ],
    if (report.accounts.isNotEmpty) ...[
      const SadafSectionTitle('به تفکیک حساب'),
      SadafList(
        children: [
          for (final slice in report.accounts)
            SadafRow(
              title: slice.title,
              caption: slice.account.accountTail == null
                  ? 'حساب بانکی'
                  : 'حساب •••• ${toPersianDigits(slice.account.accountTail!)}'
                        '\nدرآمد ${hidden ? '••••••' : formatToman(slice.incomeRial)}، '
                        'هزینه ${hidden ? '••••••' : formatToman(slice.expenseRial)}',
              icon: Icons.account_balance_outlined,
              trailing: SadafAmount(
                rial: slice.netRial,
                hidden: hidden,
                showPlus: true,
              ),
            ),
        ],
      ),
    ],
    if (report.topMerchants.isNotEmpty) ...[
      const SadafSectionTitle('فروشنده‌های پرخرج'),
      SadafList(
        children: [
          for (final merchant in report.topMerchants)
            SadafRow(
              title: merchant.name,
              caption: '${faNum(merchant.count)} خرید',
              icon: Icons.storefront_outlined,
              trailing: SadafAmount(rial: merchant.amountRial, hidden: hidden),
            ),
        ],
      ),
    ],
    const SadafSectionTitle('جداگانه حساب شده‌اند'),
    SadafList(
      children: [
        SadafRow(
          title: 'کارمزدها',
          caption: 'داخل هزینه ماه آمده‌اند',
          trailing: SadafAmount(rial: report.feesRial, hidden: hidden),
        ),
        SadafRow(
          title: 'انتقال داخلی',
          caption: report.internalTransferCount == 0
              ? 'بدون انتقال بین حساب‌های خودتان'
              : '${faNum(report.internalTransferCount)} جابه‌جایی بین حساب‌های خودتان',
          trailing: SadafAmount(
            rial: report.internalTransferRial,
            hidden: hidden,
          ),
        ),
        SadafRow(
          title: 'اصلاح موجودی',
          caption: report.adjustmentCount == 0
              ? 'بدون اصلاح سیستمی'
              : '${faNum(report.adjustmentCount)} اصلاح با تأیید شما',
          trailing: SadafAmount(
            rial: report.adjustmentNetRial,
            hidden: hidden,
            showPlus: true,
          ),
        ),
      ],
    ),
    const SizedBox(height: SadafSpace.s4),
    Text(
      'جمع‌ها از مبلغ دقیق ریالی پیامک‌ها حساب می‌شوند و فقط '
      'برای نمایش به تومان تبدیل می‌شوند؛ برای همین ممکن است '
      'با جمع ردیف‌های نمایشی چند تومان اختلاف داشته باشند.',
      style: sadafText(SadafType.cap, FontWeight.w400, SadafColor.ink2),
    ),
  ];

  List<Widget> _changeTags(MonthlyReport report) {
    Widget? tag(String label, double? percent, {required bool goodWhenUp}) {
      if (percent == null) return null;
      final up = percent >= 0;
      return SadafTag(
        label:
            '$label ${up ? 'افزایش' : 'کاهش'} '
            '${faNum(percent.abs().round())}٪ نسبت به ماه قبل',
        tone: up == goodWhenUp ? SadafTone.pos : SadafTone.neg,
      );
    }

    return [
      ?tag('درآمد', report.incomeChangePercent, goodWhenUp: true),
      ?tag('هزینه', report.expenseChangePercent, goodWhenUp: false),
    ];
  }

  Widget _dailyCard(MonthlyReport report, bool hidden) => Container(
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
            _legendDot(SadafColor.pos, 'درآمد'),
            const SizedBox(width: SadafSpace.s4),
            _legendDot(SadafColor.accent, 'هزینه'),
          ],
        ),
        const SizedBox(height: SadafSpace.s3),
        Semantics(
          label:
              'نمودار درآمد و هزینه روزانه ماه ${report.month.label}. '
              '${hidden ? 'مبالغ پنهان است' : 'مجموع درآمد ${formatToman(report.incomeRial)} تومان، '
                        'مجموع هزینه ${formatToman(report.expenseRial)} تومان'}',
          child: SizedBox(
            height: 120,
            child: CustomPaint(
              painter: _DailyChartPainter(report.daily, hidden: hidden),
              size: Size.infinite,
            ),
          ),
        ),
        const SizedBox(height: SadafSpace.s1),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Day 1 is rightmost in RTL reading order.
            Text(faNum(1), style: _axisStyle),
            Text(faNum(10), style: _axisStyle),
            Text(faNum(20), style: _axisStyle),
            Text(faNum(report.month.days), style: _axisStyle),
          ],
        ),
      ],
    ),
  );

  static final _axisStyle = sadafText(
    SadafType.cap,
    FontWeight.w500,
    SadafColor.ink2,
  );

  Widget _legendDot(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: sadafText(SadafType.cap, FontWeight.w500)),
    ],
  );

  Widget _categoryCard(List<CategorySlice> slices, bool hidden, Color color) =>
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
            for (var i = 0; i < slices.length; i++) ...[
              if (i > 0) const SizedBox(height: SadafSpace.s4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      slices[i].name,
                      style: sadafText(SadafType.body, FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${faNum((slices[i].share * 100).round())}٪',
                    style: sadafText(
                      SadafType.cap,
                      FontWeight.w500,
                      SadafColor.ink2,
                    ),
                  ),
                  const SizedBox(width: SadafSpace.s2),
                  SadafAmount(rial: slices[i].amountRial, hidden: hidden),
                ],
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(SadafRadius.pill),
                  child: LinearProgressIndicator(
                    value: slices[i].share.clamp(0.02, 1),
                    minHeight: 8,
                    color: color,
                    backgroundColor: SadafColor.track,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}

/// Daily income/expense bars. Day 1 is rightmost (RTL); hidden
/// amounts flatten to a neutral baseline.
class _DailyChartPainter extends CustomPainter {
  const _DailyChartPainter(this.daily, {required this.hidden});

  final List<DaySlice> daily;
  final bool hidden;

  @override
  void paint(Canvas canvas, Size size) {
    final baseline = Paint()..color = SadafColor.line;
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), baseline);
    if (daily.isEmpty) return;
    var maxAmount = 0;
    for (final day in daily) {
      maxAmount = math.max(
        maxAmount,
        math.max(day.incomeRial, day.expenseRial),
      );
    }
    final slot = size.width / daily.length;
    final barWidth = math.max(1.5, slot * 0.32);
    final incomePaint = Paint()..color = SadafColor.pos;
    final expensePaint = Paint()..color = SadafColor.accent;
    final flatPaint = Paint()..color = SadafColor.track;
    for (var i = 0; i < daily.length; i++) {
      final slotRight = size.width - i * slot;
      void bar(int rial, double right, Paint paint) {
        final fraction = hidden || maxAmount == 0 ? 0.04 : rial / maxAmount;
        final height = math.max(2.0, fraction * (size.height - 8));
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(
            right - barWidth,
            size.height - height,
            barWidth,
            height,
          ),
          topLeft: const Radius.circular(2),
          topRight: const Radius.circular(2),
        );
        canvas.drawRRect(rect, hidden ? flatPaint : paint);
      }

      bar(daily[i].incomeRial, slotRight - slot * 0.08, incomePaint);
      bar(
        daily[i].expenseRial,
        slotRight - slot * 0.08 - barWidth - 1,
        expensePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_DailyChartPainter old) =>
      old.daily != daily || old.hidden != hidden;
}
