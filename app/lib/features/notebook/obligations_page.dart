// Debts, installments and checks, Sadaf Stage 6 (R-092,
// N10-N14): list with filters and per-person net totals,
// detail with the remaining hero, installment schedule and
// recorded payments, cash-settlement and delete sheets, and
// the editor. UI only: every service call, validation and
// Persian message from the previous page is preserved.
// Amounts are integer Toman in the UI, exact Rial in storage;
// the global hide-amounts setting turns figures into dots.
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/figure.dart';
import '../../design/jalali_picker_sheet.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import 'link_suggestions_ui.dart';
import 'obligations.dart';
import 'reminders.dart';
import 'transaction_linking.dart';

/// N10 list. Standalone it owns its header and add button;
/// [embedded] (Notebook segment, N01) hides both because the
/// segment provides them, and the body adapts to a bounded
/// (scrolls itself) or unbounded (parent scrolls) parent.
class ObligationsPage extends StatefulWidget {
  const ObligationsPage({
    super.key,
    this.database,
    this.scheduler,
    this.clock,
    this.embedded = false,
  });

  final LocketDatabase? database;
  final ReminderScheduler? scheduler;
  final DateTime Function()? clock;
  final bool embedded;

  @override
  State<ObligationsPage> createState() => _ObligationsPageState();
}

IconData obligationKindIcon(ObligationKind kind) => switch (kind) {
  ObligationKind.debt => Icons.people_outline,
  ObligationKind.installment => Icons.receipt_long_outlined,
  ObligationKind.check => Icons.description_outlined,
};

String _jalaliLabel(JalaliDate date) =>
    '\u200f${toPersianDigits('${date.day}')} ${date.monthName} '
    '${toPersianDigits('${date.year}')}';

SadafTone _statusTone(ObligationStatus status) => switch (status) {
  ObligationStatus.overdue || ObligationStatus.bounced => SadafTone.neg,
  ObligationStatus.partial => SadafTone.warn,
  ObligationStatus.settled || ObligationStatus.returned => SadafTone.normal,
  ObligationStatus.open => SadafTone.pos,
};

class _ObligationsPageState extends State<ObligationsPage> {
  ObligationFilter _filter = ObligationFilter.all;
  List<ObligationEntry> _entries = const [];
  List<PersonTotals> _people = const [];
  ({int iOweRial, int owedToMeRial, int netRial}) _totals = (
    iOweRial: 0,
    owedToMeRial: 0,
    netRial: 0,
  );
  bool _loading = true;
  bool _failed = false;

  ObligationsService? get _service => widget.database == null
      ? null
      : ObligationsService(
          widget.database!,
          clock: widget.clock,
          scheduler: widget.scheduler,
        );

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(ObligationsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.database != widget.database) _reload();
  }

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final entries = await service.list(filter: _filter);
      final totals = await service.totals();
      final people = await service.perPersonTotals();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _totals = totals;
        _people = people;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _openEditor(ObligationEntry? entry) async {
    final service = _service;
    if (service == null) return;
    final saved = await Navigator.of(context).push<bool>(
      SadafPageRoute<bool>(
        builder: (_) => ObligationEditorPage(
          service: service,
          entry: entry,
          clock: widget.clock,
        ),
      ),
    );
    if (saved == true) await _reload();
  }

  Future<void> _openDetail(ObligationEntry entry) async {
    final service = _service;
    if (service == null) return;
    await Navigator.of(context).push<void>(
      SadafPageRoute<void>(
        builder: (_) => ObligationDetailPage(
          service: service,
          obligationId: entry.obligation.id,
          clock: widget.clock,
        ),
      ),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) {
        final children = _children(hidden);
        if (widget.embedded) {
          // No own padding: the Notebook segment already pads
          // its column (mirrors RemindersPage.embedded).
          return LayoutBuilder(
            builder: (context, constraints) => constraints.hasBoundedHeight
                ? ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: children,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: children,
                  ),
          );
        }
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: SadafAddButton(
            label: 'مورد جدید',
            onTap: _service == null ? null : () => _openEditor(null),
          ),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  children: [
                    SadafHeader(
                      title: 'بدهی‌ها و چک‌ها',
                      onBack: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(height: SadafSpace.s4),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _children(bool hidden) {
    if (_loading) return const [SadafSkeleton(bars: 3)];
    if (_failed) return [SadafErrorState(onRetry: _reload)];
    return [
      Wrap(
        spacing: SadafSpace.s2,
        runSpacing: SadafSpace.s2,
        children: [
          for (final filter in ObligationFilter.values)
            SadafChip(
              label: filter.label,
              selected: _filter == filter,
              onTap: () {
                setState(() => _filter = filter);
                _reload();
              },
            ),
        ],
      ),
      const SizedBox(height: SadafSpace.s4),
      if (_entries.isEmpty)
        SadafEmptyState(
          icon: Icons.receipt_long_outlined,
          message: _filter == ObligationFilter.all
              ? 'هنوز بدهی، قسط یا چکی ثبت نشده است. با دکمه '
                    'زیر اولین مورد را اضافه کن تا مانده و '
                    'سررسیدش را دنبال کنم.'
              : 'موردی در این دسته نیست.',
          actionLabel: _filter == ObligationFilter.all ? 'مورد جدید' : null,
          onAction: _service == null ? null : () => _openEditor(null),
        )
      else
        SadafList(
          children: [for (final entry in _entries) _entryRow(entry, hidden)],
        ),
      if (_people.isNotEmpty) ...[
        const SadafSectionTitle('حساب هر شخص'),
        SadafList(
          children: [for (final person in _people) _personRow(person, hidden)],
        ),
      ],
      if (_entries.isNotEmpty || _people.isNotEmpty) ...[
        const SizedBox(height: SadafSpace.s5),
        _overallLine(hidden),
      ],
    ];
  }

  /// Prototype N10 closing line, from the same totals the old
  /// summary card showed; the gross figures stay as a caption.
  Widget _overallLine(bool hidden) {
    final net = _totals.netRial;
    String figure(int rial) => hidden ? '••••••' : formatToman(rial.abs());
    final headline = net == 0
        ? 'حساب‌ها صاف است'
        : net < 0
        ? 'در مجموع بدهکارم: ${figure(net)} تومان'
        : 'در مجموع طلبکارم: ${figure(net)} تومان';
    return Column(
      children: [
        Text(
          headline,
          textAlign: TextAlign.center,
          style: sadafText(
            SadafType.body,
            FontWeight.w700,
            net < 0 ? SadafColor.neg : SadafColor.ink,
          ),
        ),
        const SizedBox(height: SadafSpace.s1),
        Text(
          'بدهی من ${figure(_totals.iOweRial)} تومان · '
          'طلب من ${figure(_totals.owedToMeRial)} تومان',
          textAlign: TextAlign.center,
          style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
        ),
      ],
    );
  }

  Widget _personRow(PersonTotals person, bool hidden) {
    final net = person.netRial;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s4,
        vertical: SadafSpace.s3,
      ),
      child: Row(
        children: [
          Container(
            width: SadafSize.icoBox,
            height: SadafSize.icoBox,
            decoration: const BoxDecoration(
              color: SadafColor.accentSoft,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              person.personName.isEmpty ? '؟' : person.personName[0],
              style: sadafText(
                SadafType.body,
                FontWeight.w700,
                SadafColor.accentText,
              ),
            ),
          ),
          const SizedBox(width: SadafSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.personName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: sadafText(SadafType.body, FontWeight.w700),
                ),
                Text(
                  net > 0
                      ? 'در مجموع طلبکارم'
                      : net < 0
                      ? 'در مجموع بدهکارم'
                      : 'حسابمان صاف است',
                  style: sadafText(
                    SadafType.cap,
                    FontWeight.w500,
                    SadafColor.ink2,
                  ),
                ),
              ],
            ),
          ),
          SadafAmount(
            rial: net.abs(),
            hidden: hidden,
            color: net > 0
                ? SadafColor.pos
                : net < 0
                ? SadafColor.neg
                : SadafColor.ink,
          ),
        ],
      ),
    );
  }

  Widget _entryRow(ObligationEntry entry, bool hidden) {
    final status = entry.status;
    final settled = entry.isSettled;
    final tone = _statusTone(status);
    final (iconBg, iconFg) = switch (tone) {
      SadafTone.neg => (SadafColor.negSoft, SadafColor.neg),
      SadafTone.warn => (SadafColor.warnSoft, SadafColor.warn),
      SadafTone.pos => (SadafColor.posSoft, SadafColor.pos),
      SadafTone.normal => (SadafColor.accentSoft, SadafColor.accentText),
    };
    return Semantics(
      button: true,
      label: entry.obligation.title,
      child: InkWell(
        onTap: () => _openDetail(entry),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SadafSpace.s4,
            vertical: SadafSpace.s3,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: SadafSize.icoBox,
                height: SadafSize.icoBox,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(SadafRadius.md),
                ),
                child: Icon(
                  obligationKindIcon(entry.kind),
                  size: SadafSize.icon,
                  color: iconFg,
                ),
              ),
              const SizedBox(width: SadafSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.obligation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          sadafText(
                            SadafType.body,
                            FontWeight.w700,
                            settled ? SadafColor.ink2 : SadafColor.ink,
                          ).copyWith(
                            decoration: settled
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                    ),
                    Text(
                      entry.subtitleWithoutAmount,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: sadafText(
                        SadafType.cap,
                        FontWeight.w500,
                        tone == SadafTone.neg
                            ? SadafColor.neg
                            : SadafColor.ink2,
                      ),
                    ),
                    if (!settled && entry.paidRial > 0) ...[
                      const SizedBox(height: SadafSpace.s2),
                      _progress(entry),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: SadafSpace.s2),
              if (settled)
                SadafTag(label: status.label)
              else
                SadafAmount(rial: entry.remainingRial, hidden: hidden),
              const Icon(Icons.chevron_right, size: 20, color: SadafColor.ink2),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _progress(ObligationEntry entry) => ClipRRect(
  borderRadius: BorderRadius.circular(SadafRadius.pill),
  child: LinearProgressIndicator(
    value: entry.totalRial == 0 ? 0 : entry.paidRial / entry.totalRial,
    minHeight: 6,
    backgroundColor: SadafColor.track,
    color: SadafColor.accent,
  ),
);

/// N11 detail: remaining hero, link suggestions, installment
/// schedule, recorded payments with undo, cash settlement,
/// manual link, check bounce marks, edit and delete.
class ObligationDetailPage extends StatefulWidget {
  const ObligationDetailPage({
    super.key,
    required this.service,
    required this.obligationId,
    this.clock,
  });

  final ObligationsService service;
  final String obligationId;
  final DateTime Function()? clock;

  @override
  State<ObligationDetailPage> createState() => _ObligationDetailPageState();
}

class _ObligationDetailPageState extends State<ObligationDetailPage> {
  ObligationEntry? _entry;
  List<LinkSuggestion> _suggestions = const [];
  bool _loading = true;
  bool _failed = false;

  TransactionLinkingService get _linking => TransactionLinkingService(
    widget.service.db,
    scheduler: widget.service.scheduler,
  );

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final entry = await widget.service.get(widget.obligationId);
      final suggestions = entry == null || entry.isSettled || entry.isReturned
          ? const <LinkSuggestion>[]
          : await _linking.suggestions(obligationId: widget.obligationId);
      if (!mounted) return;
      setState(() {
        _entry = entry;
        _suggestions = suggestions;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _toast(String message) => showSadafToast(context, message: message);

  /// Manual link (step 6.4): pick a bank transaction, see the
  /// effect on the remaining amount, then confirm. Different
  /// amounts are allowed; the remainder stays open.
  Future<void> _manualLink(ObligationEntry entry) async {
    final txId = await showObligationTxPicker(
      context,
      database: widget.service.db,
      entry: entry,
    );
    if (txId == null || !mounted) return;
    final candidates = await _linking.transactionsForObligation(entry);
    final chosen = candidates.where((c) => c.tx.id == txId).firstOrNull;
    if (chosen == null || !mounted) return;
    final ok = await confirmManualLink(
      context,
      targetTitle: entry.obligation.title,
      paymentRial: chosen.paymentRial,
      remainingRial: entry.remainingRial,
    );
    if (!ok || !mounted) return;
    try {
      await _linking.linkObligation(txId, entry.obligation.id);
      if (mounted) {
        showSadafSuccess(
          context,
          label: 'پیوند ثبت شد',
          kind: SadafSuccessKind.chain,
        );
      }
    } on StateError {
      if (mounted) _toast('این تراکنش قبلاً پیوند خورده است');
    } on ArgumentError {
      if (mounted) _toast('جهت این تراکنش با این مورد نمی‌خواند');
    }
    await _reload();
  }

  /// Cash settlement (step 6.5, R-046, N13): the typed amount
  /// is kept exactly (owner decision) — partial payments are
  /// allowed and the remainder stays open; validation errors
  /// keep the sheet open with the typed text untouched. No
  /// bank transaction is created, so bank balances do not
  /// change.
  Future<void> _recordPayment(ObligationEntry entry) async {
    final amountController = TextEditingController(
      text: toPersianDigits('${rialToToman(entry.nextDueRial)}'),
    );
    final noteController = TextEditingController();
    var paidDate = jalaliMonthOf(entry.nowUtc);
    String? amountError;
    final confirmed = await showSadafSheet<bool>(
      context,
      semanticLabel: 'تسویه نقدی',
      child: StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            SadafSpace.s5,
            0,
            SadafSpace.s5,
            SadafSpace.s6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تسویه نقدی',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s2),
              Text(
                'مانده: '
                '${hideAmountsSetting.value ? '••••••' : formatToman(entry.remainingRial)} '
                'تومان. پرداخت جزئی هم می‌شود؛ مانده باز می‌ماند. '
                'بدون تراکنش بانکی ثبت می‌شود و موجودی بانک‌ها '
                'تغییر نمی‌کند.',
                style: sadafText(
                  SadafType.sm,
                  FontWeight.w500,
                  SadafColor.ink2,
                ),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafField(
                label: 'مبلغ پرداختی به تومان',
                controller: amountController,
                keyboardType: TextInputType.number,
                error: amountError,
                onChanged: (_) {
                  if (amountError != null) {
                    setSheetState(() => amountError = null);
                  }
                },
              ),
              const SizedBox(height: SadafSpace.s3),
              _dateRow(
                label: 'تاریخ پرداخت',
                value: _jalaliLabel(paidDate),
                onTap: () async {
                  final picked = await showJalaliPickerSheet(
                    context,
                    initial: paidDate,
                  );
                  if (picked != null) {
                    setSheetState(() => paidDate = picked);
                  }
                },
              ),
              const SizedBox(height: SadafSpace.s3),
              SadafField(label: 'توضیح (اختیاری)', controller: noteController),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'ثبت تسویه نقدی',
                onTap: () {
                  final amount = parsePersianNumber(amountController.text);
                  if (amount == null) {
                    setSheetState(() => amountError = 'مبلغ را درست وارد کن');
                    return;
                  }
                  if (amount <= 0 || amount * 10 > entry.remainingRial) {
                    setSheetState(
                      () => amountError =
                          'مبلغ باید مثبت و حداکثر به اندازه مانده باشد',
                    );
                    return;
                  }
                  Navigator.of(context).pop(true);
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true) return;
    final amount = parsePersianNumber(amountController.text);
    if (amount == null) return;
    try {
      await widget.service.recordCashPayment(
        entry.obligation.id,
        amountToman: amount,
        // Noon Tehran on the picked Jalali day.
        paidAt: gregorianFromJalali(paidDate)
            .add(const Duration(hours: 12))
            .subtract(tehranOffset),
        note: noteController.text,
      );
      if (mounted) {
        showSadafSuccess(
          context,
          label: 'تسویه نقدی ثبت شد',
          kind: SadafSuccessKind.coin,
        );
      }
    } on ArgumentError {
      if (mounted) {
        _toast('مبلغ باید مثبت و حداکثر به اندازه مانده باشد');
      }
    }
    await _reload();
  }

  /// N14 delete sheet (was a dialog).
  Future<void> _confirmDelete(ObligationEntry entry) async {
    final ok = await showSadafSheet<bool>(
      context,
      semanticLabel: 'حذف این مورد؟',
      child: Builder(
        builder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(
            SadafSpace.s5,
            0,
            SadafSpace.s5,
            SadafSpace.s6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'حذف این مورد؟',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s2),
              Text(
                '«${entry.obligation.title}» و پرداخت‌هایش حذف می‌شوند.',
                style: sadafText(
                  SadafType.sm,
                  FontWeight.w500,
                  SadafColor.ink2,
                ),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'حذف',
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
      ),
    );
    if (ok == true) {
      await widget.service.delete(entry.obligation.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => SadafPage(
        title: entry?.obligation.title ?? 'جزئیات',
        caption: entry?.kindLabel,
        actions: [
          if (entry != null) ...[
            SadafIconButton(
              icon: Icons.edit_outlined,
              label: 'ویرایش',
              glass: true,
              onTap: () async {
                final saved = await Navigator.of(context).push<bool>(
                  SadafPageRoute<bool>(
                    builder: (_) => ObligationEditorPage(
                      service: widget.service,
                      entry: entry,
                      clock: widget.clock,
                    ),
                  ),
                );
                if (saved == true) await _reload();
              },
            ),
            const SizedBox(width: SadafSpace.s2),
            SadafIconButton(
              icon: Icons.delete_outline,
              label: 'حذف',
              glass: true,
              onTap: () => _confirmDelete(entry),
            ),
          ],
        ],
        children: [
          if (_loading)
            const SadafSkeleton(bars: 3)
          else if (_failed)
            SadafErrorState(onRetry: _reload)
          else if (entry == null)
            const SadafEmptyState(
              icon: Icons.search_off_outlined,
              message: 'این مورد پیدا نشد.',
            )
          else
            ..._detailChildren(entry, hidden),
        ],
      ),
    );
  }

  List<Widget> _detailChildren(ObligationEntry entry, bool hidden) {
    return [
      _hero(entry, hidden),
      if (_facts(entry, hidden).isNotEmpty) ...[
        const SizedBox(height: SadafSpace.s3),
        SadafFactList(facts: _facts(entry, hidden)),
      ],
      if (_suggestions.isNotEmpty) ...[
        const SizedBox(height: SadafSpace.s4),
        for (final suggestion in _suggestions) ...[
          LinkSuggestionCard(
            suggestion: suggestion,
            onConfirm: () async {
              await _linking.confirm(suggestion);
              if (mounted) {
                showSadafSuccess(
                  context,
                  label: 'پیوند ثبت شد',
                  kind: SadafSuccessKind.chain,
                );
              }
              await _reload();
            },
            onReject: () async {
              await _linking.reject(suggestion);
              await _reload();
            },
          ),
          const SizedBox(height: SadafSpace.s3),
        ],
      ],
      if (entry.schedule.isNotEmpty) ...[
        const SadafSectionTitle('جدول اقساط'),
        SadafList(
          children: [
            for (final slot in entry.schedule) _slotRow(entry, slot, hidden),
          ],
        ),
      ],
      const SadafSectionTitle('پرداخت‌های ثبت‌شده'),
      if (entry.payments.isEmpty)
        Text(
          'هنوز پرداختی ثبت نشده است.',
          style: sadafText(SadafType.body, FontWeight.w500, SadafColor.ink2),
        )
      else
        SadafList(
          children: [
            for (final payment in entry.payments) _paymentRow(payment, hidden),
          ],
        ),
      if (!entry.isSettled && !entry.isReturned) ...[
        const SizedBox(height: SadafSpace.s5),
        SadafButton(label: 'تسویه نقدی', onTap: () => _recordPayment(entry)),
        const SizedBox(height: SadafSpace.s3),
        SadafButton(
          label: 'پیوند با تراکنش بانکی',
          kind: SadafButtonKind.secondary,
          icon: Icons.link_outlined,
          onTap: () => _manualLink(entry),
        ),
      ],
      if (entry.kind == ObligationKind.check && !entry.isSettled) ...[
        const SizedBox(height: SadafSpace.s3),
        Wrap(
          spacing: SadafSpace.s2,
          runSpacing: SadafSpace.s2,
          alignment: WrapAlignment.center,
          children: [
            if (!entry.isBounced)
              SadafChip(
                label: 'برگشت خورد',
                selected: false,
                onTap: () async {
                  await widget.service.setCheckStatus(
                    entry.obligation.id,
                    'bounced',
                  );
                  await _reload();
                },
              ),
            if (!entry.isReturned)
              SadafChip(
                label: 'برگشت داده شد',
                selected: false,
                onTap: () async {
                  await widget.service.setCheckStatus(
                    entry.obligation.id,
                    'returned',
                  );
                  await _reload();
                },
              ),
            if (entry.isBounced || entry.isReturned)
              SadafChip(
                label: 'رفع برگشت',
                selected: false,
                onTap: () async {
                  await widget.service.setCheckStatus(
                    entry.obligation.id,
                    null,
                  );
                  await _reload();
                },
              ),
          ],
        ),
      ],
    ];
  }

  List<(String, String)> _facts(ObligationEntry entry, bool hidden) {
    final o = entry.obligation;
    return [
      if (o.personName != null && o.personName!.isNotEmpty)
        ('نام شخص', o.personName!),
      if (o.bankName != null) ('بانک یا وام‌دهنده', o.bankName!),
      if (o.serialTail != null)
        ('شماره چک', '…${toPersianDigits(o.serialTail!)}'),
      if (o.note != null) ('توضیح', o.note!),
    ];
  }

  /// N11 hero: remaining figure (digit roll), progress, paid /
  /// total / next-due caption and the status tag.
  Widget _hero(ObligationEntry entry, bool hidden) {
    final due = entry.nextDue;
    String figure(int rial) => hidden ? '••••••' : formatToman(rial);
    return SadafGlassPanel(
      alpha: const SadafGlass().heroAlpha + 0.25,
      blur: 30,
      radius: SadafRadius.xl,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'مانده',
            textAlign: TextAlign.center,
            style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s1),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: hidden
                      ? Text(
                          '••••••',
                          style: SadafType.style(
                            SadafType.hero,
                            FontWeight.w800,
                            color: SadafColor.ink,
                            height: SadafType.lhTight,
                          ),
                        )
                      : SadafDigitRoll(
                          figure: formatToman(entry.remainingRial),
                        ),
                ),
              ),
              const SizedBox(width: SadafSpace.s2),
              Text(
                'تومان',
                style: sadafText(
                  SadafType.sm,
                  FontWeight.w500,
                  SadafColor.ink2,
                ),
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s3),
          _progress(entry),
          const SizedBox(height: SadafSpace.s2),
          Text(
            'پرداخت‌شده ${figure(entry.paidRial)} از مبلغ کل '
            '${figure(entry.totalRial)}'
            '${due == null ? '' : ' · سررسید بعدی: ${_jalaliLabel(due)}'}',
            textAlign: TextAlign.center,
            style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s2),
          Center(
            child: SadafTag(
              label: entry.status.label,
              tone: _statusTone(entry.status),
            ),
          ),
        ],
      ),
    );
  }

  Widget _slotRow(ObligationEntry entry, InstallmentSlot slot, bool hidden) {
    final today = jalaliMonthOf(entry.nowUtc);
    final overdue =
        !slot.isPaid && jalaliDayNumber(slot.due) < jalaliDayNumber(today);
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s4,
        vertical: SadafSpace.s3,
      ),
      child: Row(
        children: [
          Container(
            width: SadafSize.icoBox,
            height: SadafSize.icoBox,
            decoration: BoxDecoration(
              color: slot.isPaid
                  ? SadafColor.posSoft
                  : overdue
                  ? SadafColor.negSoft
                  : SadafColor.accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              slot.isPaid
                  ? Icons.check
                  : overdue
                  ? Icons.error_outline
                  : Icons.schedule_outlined,
              size: SadafSize.icon,
              color: slot.isPaid
                  ? SadafColor.pos
                  : overdue
                  ? SadafColor.neg
                  : SadafColor.accentText,
            ),
          ),
          const SizedBox(width: SadafSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '\u200fقسط ${toPersianDigits('${slot.index + 1}')} از '
                  '${toPersianDigits('${entry.schedule.length}')}',
                  style: sadafText(SadafType.body, FontWeight.w700),
                ),
                Text(
                  slot.isPaid
                      ? 'تسویه‌شده'
                      : 'سررسید ${_jalaliLabel(slot.due)}'
                            '${slot.isPartial ? '، بخشی پرداخت شده' : ''}',
                  style: sadafText(
                    SadafType.cap,
                    FontWeight.w500,
                    overdue ? SadafColor.neg : SadafColor.ink2,
                  ),
                ),
              ],
            ),
          ),
          SadafAmount(
            rial: slot.isPaid ? slot.amountRial : slot.remainingRial,
            hidden: hidden,
          ),
        ],
      ),
    );
  }

  Widget _paymentRow(ObligationPayment payment, bool hidden) {
    final local = payment.paidAt.toUtc().add(tehranOffset);
    final j = jalaliFromGregorian(local);
    final linked = payment.linkedTransactionId != null;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s4,
        vertical: SadafSpace.s3,
      ),
      child: Row(
        children: [
          Container(
            width: SadafSize.icoBox,
            height: SadafSize.icoBox,
            decoration: BoxDecoration(
              color: SadafColor.accentSoft,
              borderRadius: BorderRadius.circular(SadafRadius.md),
            ),
            child: const Icon(
              Icons.payments_outlined,
              size: SadafSize.icon,
              color: SadafColor.accentText,
            ),
          ),
          const SizedBox(width: SadafSpace.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SadafAmount(
                  rial: payment.amountRial,
                  hidden: hidden,
                  unit: true,
                ),
                Text(
                  '${payment.settleKind == 'bank' ? 'بانکی' : 'تسویه نقدی'}'
                  ' · ${_jalaliLabel(j)}'
                  '${payment.note != null ? '، ${payment.note}' : ''}',
                  style: sadafText(
                    SadafType.cap,
                    FontWeight.w500,
                    SadafColor.ink2,
                  ),
                ),
              ],
            ),
          ),
          SadafTapTarget(
            semanticLabel: linked ? 'برداشتن پیوند' : 'واگردانی پرداخت',
            onTap: () async {
              if (linked) {
                await _linking.unlinkObligationPayment(payment.id);
                if (mounted) _toast('پیوند برداشته شد و مانده برگشت');
              } else {
                await widget.service.deletePayment(payment.id);
                if (mounted) _toast('پرداخت واگردانده شد');
              }
              await _reload();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: SadafSpace.s2,
                vertical: SadafSpace.s2,
              ),
              child: Text(
                linked ? 'برداشتن پیوند' : 'واگردانی پرداخت',
                style: sadafText(
                  SadafType.sm,
                  FontWeight.w700,
                  SadafColor.accentText,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Picker field row shared by the editor and the cash sheet
/// (Jalali date N09, installment interval).
Widget _dateRow({
  required String label,
  required String value,
  required VoidCallback onTap,
  IconData icon = Icons.calendar_month_outlined,
}) {
  return Semantics(
    button: true,
    label: '$label $value',
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SadafRadius.lg),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: SadafSpace.s4,
          vertical: SadafSpace.s3,
        ),
        decoration: BoxDecoration(
          color: SadafColor.surface,
          borderRadius: BorderRadius.circular(SadafRadius.lg),
          border: Border.all(color: SadafColor.edge),
        ),
        child: Row(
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: sadafText(
                      SadafType.cap,
                      FontWeight.w500,
                      SadafColor.ink2,
                    ),
                  ),
                  Text(
                    value,
                    style: sadafText(SadafType.body, FontWeight.w700),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 20, color: SadafColor.ink2),
          ],
        ),
      ),
    ),
  );
}

/// Parses an owner-typed number in Persian, Arabic or Latin
/// digits, ignoring thousand separators.
int? parsePersianNumber(String text) {
  var s = text.trim().replaceAll('٬', '').replaceAll(',', '');
  s = s.replaceAllMapped(RegExp(r'[۰-۹]'), (m) {
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    return '${fa.indexOf(m.group(0)!)}';
  });
  s = s.replaceAllMapped(RegExp(r'[٠-٩]'), (m) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    return '${ar.indexOf(m.group(0)!)}';
  });
  return int.tryParse(s);
}

/// Compatibility wrapper: the picker itself now lives in
/// design/jalali_picker_sheet.dart (N09).
Future<JalaliDate?> showJalaliDateSheet(
  BuildContext context,
  JalaliDate initial,
) => showJalaliPickerSheet(context, initial: initial);

/// N12 editor. The five type chips map to kind + direction;
/// installment plans add count and interval, checks add bank
/// and serial tail. Optional fields sit behind «جزئیات بیشتر»
/// for debts/claims and are shown directly for installments
/// and checks, as the prototype draws them.
class ObligationEditorPage extends StatefulWidget {
  const ObligationEditorPage({
    super.key,
    required this.service,
    this.entry,
    this.clock,
  });

  final ObligationsService service;
  final ObligationEntry? entry;
  final DateTime Function()? clock;

  @override
  State<ObligationEditorPage> createState() => _ObligationEditorPageState();
}

enum _EditorType {
  debt('بدهی', ObligationKind.debt, ObligationDirection.owe),
  claim('طلب', ObligationKind.debt, ObligationDirection.owed),
  installment('اقساط', ObligationKind.installment, ObligationDirection.owe),
  checkIssued('چک صادره', ObligationKind.check, ObligationDirection.owe),
  checkReceived('چک دریافتی', ObligationKind.check, ObligationDirection.owed);

  const _EditorType(this.label, this.kind, this.direction);
  final String label;
  final ObligationKind kind;
  final ObligationDirection direction;
}

class _ObligationEditorPageState extends State<ObligationEditorPage> {
  late _EditorType _type;
  late final TextEditingController _title;
  late final TextEditingController _person;
  late final TextEditingController _amount;
  late final TextEditingController _count;
  late final TextEditingController _bank;
  late final TextEditingController _serial;
  late final TextEditingController _note;
  late JalaliDate _due;
  late int _intervalMonths;
  bool _saving = false;
  bool _moreOpen = false;
  String? _titleError;
  String? _amountError;
  String? _countError;
  // Audit R-096 L-15: dirty snapshot for the discard guard.
  late final String _initialSnapshot;
  bool _saved = false;
  String _snapshot() => [
    _type.name,
    _title.text,
    _person.text,
    _amount.text,
    _count.text,
    _bank.text,
    _serial.text,
    _note.text,
    _due.year,
    _due.month,
    _due.day,
    _intervalMonths,
  ].join('\u0000');
  bool get _dirty => _snapshot() != _initialSnapshot;
  void _edited() {
    if (mounted) setState(() {});
  }

  bool get _isNew => widget.entry == null;
  bool get _isInstallment => _type.kind == ObligationKind.installment;
  bool get _isCheck => _type.kind == ObligationKind.check;

  /// Installments/checks draw their optional fields directly
  /// (N12); debts/claims keep them behind «جزئیات بیشتر».
  bool get _showOptional => _moreOpen || _isInstallment || _isCheck;

  @override
  void initState() {
    super.initState();
    final o = widget.entry?.obligation;
    final now = (widget.clock?.call() ?? DateTime.now().toUtc()).add(
      tehranOffset,
    );
    final nextMonth = jalaliFromGregorian(now.add(const Duration(days: 30)));
    _type = o == null
        ? _EditorType.debt
        : _EditorType.values.firstWhere(
            (t) => t.kind.name == o.kind && t.direction.name == o.direction,
            orElse: () => _EditorType.debt,
          );
    _title = TextEditingController(text: o?.title ?? '');
    _person = TextEditingController(text: o?.personName ?? '');
    _amount = TextEditingController(
      text: o == null ? '' : toPersianDigits('${rialToToman(o.totalRial)}'),
    );
    _count = TextEditingController(
      text: toPersianDigits('${o?.installmentCount ?? 12}'),
    );
    _bank = TextEditingController(text: o?.bankName ?? '');
    _serial = TextEditingController(text: o?.serialTail ?? '');
    _note = TextEditingController(text: o?.note ?? '');
    _due = o == null ? nextMonth : JalaliDate(o.dueYear, o.dueMonth, o.dueDay);
    _intervalMonths = o?.intervalMonths ?? 1;
    _moreOpen =
        (o?.personName?.isNotEmpty ?? false) || (o?.note?.isNotEmpty ?? false);
    for (final c in [_title, _person, _amount, _count, _bank, _serial, _note]) {
      c.addListener(_edited);
    }
    _initialSnapshot = _snapshot();
  }

  @override
  void dispose() {
    _title.dispose();
    _person.dispose();
    _amount.dispose();
    _count.dispose();
    _bank.dispose();
    _serial.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parsePersianNumber(_amount.text);
    final count = parsePersianNumber(_count.text);
    setState(() {
      _titleError = _title.text.trim().isEmpty ? 'عنوان را بنویس' : null;
      _amountError = amount == null || amount <= 0
          ? 'مبلغ به تومان را درست وارد کن'
          : null;
      _countError = _isInstallment && (count == null || count < 1)
          ? 'تعداد اقساط را درست وارد کن'
          : null;
    });
    if (_titleError != null || _amountError != null || _countError != null) {
      return;
    }
    setState(() => _saving = true);
    final draft = ObligationDraft(
      kind: _type.kind,
      direction: _type.direction,
      title: _title.text,
      personName: _person.text,
      totalToman: amount!,
      dueYear: _due.year,
      dueMonth: _due.month,
      dueDay: _due.day,
      installmentCount: count,
      intervalMonths: _intervalMonths,
      bankName: _bank.text,
      serialTail: _serial.text,
      note: _note.text,
    );
    try {
      if (_isNew) {
        await widget.service.create(draft);
      } else {
        await widget.service.update(widget.entry!.obligation.id, draft);
      }
    } on ArgumentError {
      if (mounted) {
        setState(() {
          _saving = false;
          _amountError = 'مبلغ کل نمی‌تواند از پرداخت‌شده کمتر شود';
        });
      }
      return;
    }
    if (mounted) {
      showSadafSuccess(context, label: 'ذخیره شد');
      setState(() => _saved = true);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showJalaliPickerSheet(context, initial: _due);
    if (picked != null && mounted) setState(() => _due = picked);
  }

  Future<void> _pickInterval() async {
    const options = [
      (1, 'هر ماه'),
      (2, 'هر دو ماه'),
      (3, 'هر سه ماه'),
      (6, 'هر شش ماه'),
    ];
    final picked = await showSadafSheet<int>(
      context,
      semanticLabel: 'فاصله اقساط',
      child: Builder(
        builder: (context) => Padding(
          padding: const EdgeInsets.fromLTRB(
            SadafSpace.s5,
            0,
            SadafSpace.s5,
            SadafSpace.s6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'فاصله اقساط',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s3),
              SadafList(
                children: [
                  for (final (months, label) in options)
                    SadafRow(
                      title: label,
                      trailing: _intervalMonths == months
                          ? const Icon(
                              Icons.check,
                              size: 20,
                              color: SadafColor.pos,
                            )
                          : null,
                      onTap: () => Navigator.of(context).pop(months),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _intervalMonths = picked);
    }
  }

  String get _intervalLabel => switch (_intervalMonths) {
    1 => 'هر ماه',
    2 => 'هر دو ماه',
    3 => 'هر سه ماه',
    6 => 'هر شش ماه',
    _ => 'هر ${toPersianDigits('$_intervalMonths')} ماه',
  };

  @override
  Widget build(BuildContext context) {
    return SadafDirtyGuard(
      dirty: _dirty,
      allowPop: _saved,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        SadafHeader(
                          title: _isNew ? 'مورد جدید' : 'ویرایش مورد',
                          onBack: () => Navigator.of(context).maybePop(),
                        ),
                        const SizedBox(height: SadafSpace.s4),
                        Text(
                          'نوع مورد',
                          style: sadafText(
                            SadafType.sm,
                            FontWeight.w600,
                            SadafColor.ink2,
                          ),
                        ),
                        const SizedBox(height: SadafSpace.s2),
                        Wrap(
                          spacing: SadafSpace.s2,
                          runSpacing: SadafSpace.s2,
                          children: [
                            for (final type in _EditorType.values)
                              SadafChip(
                                label: type.label,
                                selected: _type == type,
                                onTap: () => setState(() => _type = type),
                              ),
                          ],
                        ),
                        const SizedBox(height: SadafSpace.s4),
                        SadafField(
                          label: 'عنوان',
                          controller: _title,
                          hint: 'مثلاً وام خودرو یا بدهی به علی',
                          error: _titleError,
                          onChanged: (_) {
                            if (_titleError != null) {
                              setState(() => _titleError = null);
                            }
                          },
                        ),
                        const SizedBox(height: SadafSpace.s3),
                        SadafField(
                          label: _isInstallment
                              ? 'مبلغ کل اقساط به تومان'
                              : 'مبلغ به تومان',
                          controller: _amount,
                          keyboardType: TextInputType.number,
                          error: _amountError,
                          onChanged: (_) {
                            if (_amountError != null) {
                              setState(() => _amountError = null);
                            }
                          },
                        ),
                        if (_isInstallment) ...[
                          const SizedBox(height: SadafSpace.s3),
                          SadafField(
                            label: 'تعداد اقساط',
                            controller: _count,
                            keyboardType: TextInputType.number,
                            error: _countError,
                            onChanged: (_) {
                              if (_countError != null) {
                                setState(() => _countError = null);
                              }
                            },
                          ),
                          const SizedBox(height: SadafSpace.s3),
                          _dateRow(
                            label: 'فاصله اقساط',
                            value: _intervalLabel,
                            icon: Icons.repeat_outlined,
                            onTap: _pickInterval,
                          ),
                        ],
                        const SizedBox(height: SadafSpace.s3),
                        _dateRow(
                          label: _isInstallment
                              ? 'سررسید قسط اول'
                              : 'تاریخ سررسید',
                          value: _jalaliLabel(_due),
                          onTap: _pickDate,
                        ),
                        if (!_isInstallment && !_isCheck) ...[
                          const SizedBox(height: SadafSpace.s2),
                          SadafTapTarget(
                            semanticLabel: 'جزئیات بیشتر',
                            expanded: _moreOpen,
                            onTap: () => setState(() => _moreOpen = !_moreOpen),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: SadafSpace.s2,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'جزئیات بیشتر',
                                    style: sadafText(
                                      SadafType.body,
                                      FontWeight.w700,
                                      SadafColor.accentText,
                                    ),
                                  ),
                                  Icon(
                                    _moreOpen
                                        ? Icons.expand_less
                                        : Icons.expand_more,
                                    size: 20,
                                    color: SadafColor.accentText,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (_showOptional) ...[
                          const SizedBox(height: SadafSpace.s3),
                          SadafField(
                            label: 'نام شخص (اختیاری)',
                            controller: _person,
                          ),
                          if (_isCheck || _isInstallment) ...[
                            const SizedBox(height: SadafSpace.s3),
                            SadafField(
                              label: _isCheck
                                  ? 'بانک چک (اختیاری)'
                                  : 'بانک یا وام‌دهنده (اختیاری)',
                              controller: _bank,
                            ),
                          ],
                          if (_isCheck) ...[
                            const SizedBox(height: SadafSpace.s3),
                            SadafField(
                              label: 'چند رقم آخر شماره چک (اختیاری)',
                              controller: _serial,
                              keyboardType: TextInputType.number,
                            ),
                          ],
                          const SizedBox(height: SadafSpace.s3),
                          SadafField(
                            label: 'توضیح (اختیاری)',
                            controller: _note,
                          ),
                        ],
                        const SizedBox(height: SadafSpace.s4),
                        Text(
                          'برای سررسید، خودکار یک یادآوری یک روز قبل ساخته '
                          'می‌شود. مبلغ‌ها به تومان وارد می‌شوند.',
                          style: sadafText(
                            SadafType.cap,
                            FontWeight.w500,
                            SadafColor.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    child: SadafButton(
                      label: 'ذخیره',
                      loading: _saving,
                      onTap: _saving ? null : _save,
                    ),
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
