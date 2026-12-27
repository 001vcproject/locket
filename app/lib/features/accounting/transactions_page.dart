/// Transactions (C04-C08), Sadaf Phase 2 Stage 5 (R-092).
///
/// Layout per prototype/redesign + SCREENS.md: search, filter
/// chips, category/account picker sheets, rows grouped by Jalali
/// day, show more; detail sheet with amount, category tag, fact
/// list, suggestion, category chips (chip flight to the tag,
/// MOTION.md #6), reason and notebook link. Internal transfers
/// show the notice instead of categories. Logic (filters,
/// categories, suggestions, linking) is untouched; amounts are
/// integer Toman, hidden as dots.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import 'accounts.dart';
import 'accounts_page.dart' show jalaliDateTimeLabel;
import 'banks.dart';
import '../notebook/link_suggestions_ui.dart';
import '../notebook/transaction_linking.dart';
import 'categories.dart';
import 'transactions.dart';

/// Standalone page (pushed from Home/search).
class TransactionsPage extends StatelessWidget {
  const TransactionsPage({super.key, required this.database});

  final LocketDatabase database;

  @override
  Widget build(BuildContext context) => SadafPage(
    title: 'تراکنش‌ها',
    children: [TransactionsView(database: database)],
  );
}

/// Embeddable list used by the Accounts tab segment.
class TransactionsView extends StatefulWidget {
  const TransactionsView({super.key, required this.database});

  final LocketDatabase database;

  @override
  State<TransactionsView> createState() => _TransactionsViewState();
}

class _TransactionsViewState extends State<TransactionsView> {
  static const _pageSize = 50;

  TxFilter _filter = const TxFilter();
  List<TxRow> _rows = const [];
  List<BankAccount> _accounts = const [];
  List<TxCategory> _categories = const [];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  final _search = TextEditingController();
  Timer? _searchDebounce;
  int _loadGeneration = 0;
  bool _detectedTransfers = false;

  TransactionsService get _service => TransactionsService(widget.database);

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (!reset && (_loadingMore || _rows.length >= _total)) return;
    final generation = ++_loadGeneration;
    setState(() {
      if (reset) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
    });
    final service = _service;
    if (!_detectedTransfers) {
      _detectedTransfers = true;
      await service.detectInternalTransfers(
        enabled: transferDetectSetting.value,
      );
    }
    final (accounts, categories, total, page) = await (
      (widget.database.select(
        widget.database.bankAccounts,
      )..where((t) => t.deletedAt.isNull() & t.archived.equals(false))).get(),
      service.categories.all(),
      service.count(_filter),
      service.page(
        _filter,
        limit: _pageSize,
        offset: reset ? 0 : _rows.length,
        suggest: categorySuggestSetting.value,
      ),
    ).wait;
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _accounts = accounts;
      _categories = categories;
      _total = total;
      _rows = reset ? page : [..._rows, ...page];
      _loading = false;
      _loadingMore = false;
    });
  }

  void _apply(TxFilter filter) {
    setState(() => _filter = filter);
    _load(reset: true);
  }

  Future<void> _acceptSuggestion(TxRow row) async {
    final suggestion = row.suggestionCategory;
    if (suggestion == null) return;
    await _service.setCategory(row.tx.id, suggestion.id);
    if (mounted) {
      showSadafToast(context, message: 'دسته «${suggestion.name}» ثبت شد');
    }
    await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) {
        final groups = _service.groupByDay(_rows);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _searchField(),
            const SizedBox(height: SadafSpace.s3),
            _filterChips(),
            const SizedBox(height: SadafSpace.s2),
            _pickerChips(),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: SadafSpace.s4),
                child: SadafSkeleton(bars: 4),
              )
            else if (_rows.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: SadafSpace.s6),
                child: SadafEmptyState(
                  icon: Icons.search_off_outlined,
                  message: 'تراکنشی با این فیلتر پیدا نشد',
                ),
              )
            else ...[
              for (final group in groups) ...[
                Padding(
                  padding: const EdgeInsets.only(
                    top: SadafSpace.s4,
                    bottom: SadafSpace.s2,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      group.label,
                      style: sadafText(
                        SadafType.sm,
                        FontWeight.w700,
                        SadafColor.ink2,
                      ),
                    ),
                  ),
                ),
                SadafList(
                  children: [
                    for (final row in group.rows) ...[
                      _rowTile(row, hidden),
                      if (row.suggestionCategory != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            SadafSpace.s4,
                            0,
                            SadafSpace.s4,
                            SadafSpace.s3,
                          ),
                          child: SadafBanner(
                            text: 'پیشنهاد: ${row.suggestionCategory!.name}',
                            icon: Icons.auto_awesome_outlined,
                            onTap: () => _acceptSuggestion(row),
                          ),
                        ),
                    ],
                  ],
                ),
              ],
              if (_rows.length < _total) ...[
                const SizedBox(height: SadafSpace.s4),
                SadafButton(
                  label:
                      'نمایش بیشتر (${faNum(_total - _rows.length)} تراکنش دیگر)',
                  kind: SadafButtonKind.secondary,
                  loading: _loadingMore,
                  onTap: () => _load(reset: false),
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _searchField() => Semantics(
    label: 'جست‌وجو در تراکنش‌ها',
    textField: true,
    child: TextField(
      controller: _search,
      style: sadafText(SadafType.body, FontWeight.w500),
      decoration: InputDecoration(
        hintText: 'جست‌وجو در تراکنش‌ها',
        hintStyle: sadafText(SadafType.body, FontWeight.w400, SadafColor.ink2),
        prefixIcon: const Icon(Icons.search, color: SadafColor.ink2),
        filled: true,
        fillColor: SadafColor.field,
        constraints: const BoxConstraints(minHeight: SadafSize.btn),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: SadafSpace.s4,
          vertical: SadafSpace.s3,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SadafRadius.md),
          borderSide: const BorderSide(color: SadafColor.fieldLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SadafRadius.md),
          borderSide: const BorderSide(color: SadafColor.accent, width: 2),
        ),
      ),
      onChanged: (value) {
        _searchDebounce?.cancel();
        _searchDebounce = Timer(
          const Duration(milliseconds: 250),
          () => _apply(_filter.copyWith(query: value.trim())),
        );
      },
    ),
  );

  Widget _chipRow(List<Widget> chips) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var i = 0; i < chips.length; i++) ...[
          if (i > 0) const SizedBox(width: SadafSpace.s2),
          chips[i],
        ],
      ],
    ),
  );

  Widget _filterChips() {
    final chips = <(String, bool, VoidCallback)>[
      (
        'همه',
        _filter.direction == null &&
            _filter.categoryId == null &&
            !_filter.onlyInternalTransfers,
        () => _apply(
          _filter.copyWith(
            clearDirection: true,
            clearCategory: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'واریز',
        _filter.direction == 'credit',
        () => _apply(
          _filter.copyWith(
            direction: 'credit',
            clearCategory: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'برداشت',
        _filter.direction == 'debit',
        () => _apply(
          _filter.copyWith(
            direction: 'debit',
            clearCategory: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'بدون دسته',
        _filter.categoryId == 'none',
        () => _apply(
          _filter.copyWith(
            categoryId: 'none',
            clearDirection: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'انتقال داخلی',
        _filter.onlyInternalTransfers,
        () => _apply(
          _filter.copyWith(
            onlyInternalTransfers: true,
            clearDirection: true,
            clearCategory: true,
          ),
        ),
      ),
    ];
    return _chipRow([
      for (final (label, selected, onTap) in chips)
        SadafChip(label: label, selected: selected, onTap: onTap),
    ]);
  }

  Widget _pickerChips() {
    final selectedCategory = _categories
        .where((c) => c.id == _filter.categoryId)
        .firstOrNull;
    final selectedAccount = _accounts
        .where((a) => a.id == _filter.accountId)
        .firstOrNull;
    return _chipRow([
      SadafChip(
        label: selectedCategory?.name ?? 'دسته',
        selected: selectedCategory != null,
        onTap: _pickCategoryFilter,
      ),
      SadafChip(
        label: selectedAccount == null
            ? 'همه حساب‌ها'
            : AccountView(
                account: selectedAccount,
                bank: bankInfoOf(selectedAccount.bank),
                recent: const [],
                openDiscrepancies: 0,
              ).title,
        selected: selectedAccount != null,
        onTap: _pickAccountFilter,
      ),
    ]);
  }

  Future<void> _pickCategoryFilter() async {
    final picked = await showSadafSheet<String>(
      context,
      semanticLabel: 'فیلتر دسته',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'فیلتر دسته',
              style: sadafText(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafList(
              children: [
                SadafRow(
                  title: 'همه',
                  showChevron: true,
                  trailing: _filter.categoryId == null
                      ? const Icon(Icons.check, color: SadafColor.accent)
                      : null,
                  onTap: () => Navigator.of(context).pop(''),
                ),
                for (final category in _categories)
                  SadafRow(
                    title: category.name,
                    showChevron: true,
                    trailing: _filter.categoryId == category.id
                        ? const Icon(Icons.check, color: SadafColor.accent)
                        : null,
                    onTap: () => Navigator.of(context).pop(category.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    _apply(
      picked.isEmpty
          ? _filter.copyWith(clearCategory: true)
          : _filter.copyWith(
              categoryId: picked,
              clearDirection: true,
              onlyInternalTransfers: false,
            ),
    );
  }

  Future<void> _pickAccountFilter() async {
    final picked = await showSadafSheet<String>(
      context,
      semanticLabel: 'فیلتر حساب',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'همه حساب‌ها',
              style: sadafText(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafList(
              children: [
                SadafRow(
                  title: 'همه حساب‌ها',
                  showChevron: true,
                  trailing: _filter.accountId == null
                      ? const Icon(Icons.check, color: SadafColor.accent)
                      : null,
                  onTap: () => Navigator.of(context).pop(''),
                ),
                for (final account in _accounts)
                  SadafRow(
                    title: AccountView(
                      account: account,
                      bank: bankInfoOf(account.bank),
                      recent: const [],
                      openDiscrepancies: 0,
                    ).title,
                    caption: account.accountTail == null
                        ? null
                        : '•••• ${toPersianDigits(account.accountTail!)}',
                    showChevron: true,
                    trailing: _filter.accountId == account.id
                        ? const Icon(Icons.check, color: SadafColor.accent)
                        : null,
                    onTap: () => Navigator.of(context).pop(account.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    _apply(
      picked.isEmpty
          ? _filter.copyWith(clearAccount: true)
          : _filter.copyWith(accountId: picked),
    );
  }

  Widget _rowTile(TxRow row, bool hidden) {
    final categoryName = row.isInternalTransfer
        ? 'انتقال داخلی'
        : (row.category?.name ?? 'بدون دسته');
    final reason = row.tx.reason?.trim();
    final caption = [
      '${row.bank.name} · ${_whenLabel(row.effectiveAt)} · $categoryName',
      if (reason != null && reason.isNotEmpty) reason,
    ].join('\n');
    return SadafTxRow(
      title: row.title,
      caption: caption,
      signedRial: row.signedRial,
      isCredit: row.isCredit,
      isInternal: row.isInternalTransfer,
      hidden: hidden,
      onTap: () => _detail(row),
    );
  }

  Future<void> _detail(TxRow row) async {
    await showTransactionDetail(context, database: widget.database, row: row);
    if (mounted) await _load(reset: true);
  }
}

/// «امروز، ۱۷:۴۲» / «دیروز، ۲۱:۳۰» / «۳ دی ۱۴۰۵، ۱۱:۰۰».
String _whenLabel(DateTime utc) {
  final wall = utc.toUtc().add(const Duration(hours: 3, minutes: 30));
  final hh = wall.hour.toString().padLeft(2, '0');
  final mm = wall.minute.toString().padLeft(2, '0');
  return '${jalaliDayLabel(utc)}، ${toPersianDigits('$hh:$mm')}';
}

/// Transaction detail sheet; also opened from Home recent rows.
Future<void> showTransactionDetail(
  BuildContext context, {
  required LocketDatabase database,
  required TxRow row,
}) {
  return showSadafSheet<void>(
    context,
    semanticLabel: 'جزئیات تراکنش',
    child: _TransactionDetail(database: database, initial: row),
  );
}

class _TransactionDetail extends StatefulWidget {
  const _TransactionDetail({required this.database, required this.initial});

  final LocketDatabase database;
  final TxRow initial;

  @override
  State<_TransactionDetail> createState() => _TransactionDetailState();
}

class _TransactionDetailState extends State<_TransactionDetail> {
  late BankTransaction _tx;
  List<TxCategory> _categories = const [];
  TxCategory? _suggestion;
  List<LinkSuggestion> _linkSuggestions = const [];
  LinkedTarget _linked = const LinkedTarget();
  final _reason = TextEditingController();
  bool _busy = false;
  bool _allCategories = false;

  /// Chip flight (MOTION.md #6): chosen chip flies to the tag.
  final _tagKey = GlobalKey();
  final _chipKeys = <String, GlobalKey>{};

  TransactionsService get _service => TransactionsService(widget.database);
  bool get _isCredit => _tx.direction == 'credit';
  bool get _isInternal => _tx.transferGroupId != null;

  @override
  void initState() {
    super.initState();
    _tx = widget.initial.tx;
    _reason.text = _tx.reason ?? '';
    _suggestion = widget.initial.suggestionCategory;
    _loadCategories();
    _loadLinking();
  }

  TransactionLinkingService get _linking =>
      TransactionLinkingService(widget.database);

  Future<void> _loadLinking() async {
    final linked = await _linking.linkedTarget(_tx.id);
    final suggestions = linked.isLinked
        ? const <LinkSuggestion>[]
        : await _linking.suggestions(transactionId: _tx.id);
    if (!mounted) return;
    setState(() {
      _linked = linked;
      _linkSuggestions = suggestions;
    });
  }

  Future<void> _manualLink() async {
    final chosen = await showTxTargetPicker(
      context,
      database: widget.database,
      tx: _tx,
    );
    if (chosen == null || !mounted) return;
    final (kind, targetId) = chosen;
    try {
      if (kind == LinkTargetKind.obligation) {
        final targets = await _linking.targetsForTransaction(_tx);
        final entry = targets.obligations
            .where((e) => e.obligation.id == targetId)
            .firstOrNull;
        if (entry == null || !mounted) return;
        final payment = _tx.amountRial < entry.remainingRial
            ? _tx.amountRial
            : entry.remainingRial;
        final ok = await confirmManualLink(
          context,
          targetTitle: entry.obligation.title,
          paymentRial: payment,
          remainingRial: entry.remainingRial,
        );
        if (!ok || !mounted) return;
        await _linking.linkObligation(_tx.id, targetId);
      } else {
        await _linking.linkReminder(_tx.id, targetId);
      }
      if (mounted) showSadafToast(context, message: 'پیوند ثبت شد');
    } on StateError {
      if (mounted) {
        showSadafToast(context, message: 'این تراکنش قبلاً پیوند خورده است');
      }
    } on ArgumentError {
      if (mounted) {
        showSadafToast(context, message: 'جهت این تراکنش با آن مورد نمی‌خواند');
      }
    }
    await _refreshTx();
    await _loadLinking();
  }

  Future<void> _unlink() async {
    final payment = _linked.payment;
    final reminder = _linked.reminder;
    if (payment != null) {
      await _linking.unlinkObligationPayment(payment.id);
    } else if (reminder != null) {
      await _linking.unlinkReminder(reminder.reminder.id);
    }
    if (mounted) showSadafToast(context, message: 'پیوند برداشته شد');
    await _refreshTx();
    await _loadLinking();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final categories = await _service.categories.all();
    if (mounted) setState(() => _categories = categories);
  }

  Future<void> _refreshTx() async {
    final fresh = await _service.byId(_tx.id);
    if (fresh != null && mounted) setState(() => _tx = fresh);
  }

  Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Chip flight: a clone of the chosen chip arcs to the header
  /// tag over 520ms; reduced motion just updates the tag.
  void _flyChip(String label, Rect? from) {
    if (from == null || sadafReduceMotion(context)) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _FlyingChip(
        label: label,
        from: from,
        to: () => _rectOf(_tagKey),
        onDone: entry.remove,
      ),
    );
    overlay.insert(entry);
  }

  Future<void> _pickCategory(TxCategory? category) async {
    final from = category == null
        ? null
        : _rectOf(_chipKeys[category.id] ?? GlobalKey());
    setState(() => _busy = true);
    await _service.setCategory(_tx.id, category?.id);
    await _refreshTx();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (category != null) _suggestion = null;
    });
    if (category != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _flyChip(category.name, from),
      );
    }
    showSadafToast(
      context,
      message: category == null
          ? 'دسته حذف شد'
          : 'دسته «${category.name}» ثبت شد و برای پیشنهادهای بعدی یاد گرفته شد',
    );
  }

  Future<void> _addCategory() async {
    final controller = TextEditingController();
    final name = await showSadafSheet<String>(
      context,
      semanticLabel: 'دسته تازه',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Builder(
          builder: (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'دسته تازه',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafField(
                label: 'نام دسته',
                controller: controller,
                hint: 'نام دسته',
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'افزودن',
                onTap: () =>
                    Navigator.of(sheetContext).pop(controller.text.trim()),
              ),
              const SizedBox(height: SadafSpace.s2),
              SadafButton(
                label: 'لغو',
                kind: SadafButtonKind.text,
                onTap: () => Navigator.of(sheetContext).pop(),
              ),
            ],
          ),
        ),
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    final id = await _service.categories.add(
      name,
      _isCredit ? CategoryKind.income : CategoryKind.expense,
    );
    await _loadCategories();
    final created = await _service.categories.byId(id);
    if (created != null) await _pickCategory(created);
  }

  /// ویرایش دسته‌ها list (C08) → rename/hide sheet.
  Future<void> _editCategories(List<TxCategory> picker) async {
    final chosen = await showSadafSheet<TxCategory>(
      context,
      semanticLabel: 'ویرایش دسته‌ها',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Builder(
          builder: (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'ویرایش دسته‌ها',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafList(
                children: [
                  for (final category in picker)
                    SadafRow(
                      title: category.name,
                      icon: Icons.settings_outlined,
                      showChevron: true,
                      onTap: () => Navigator.of(sheetContext).pop(category),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && mounted) await _editCategory(chosen);
  }

  Future<void> _editCategory(TxCategory category) async {
    final controller = TextEditingController(text: category.name);
    final action = await showSadafSheet<String>(
      context,
      semanticLabel: 'تغییر نام یا پنهان کردن دسته',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Builder(
          builder: (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تغییر نام یا پنهان کردن دسته',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafField(label: 'نام دسته', controller: controller),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'ذخیره نام',
                onTap: () => Navigator.of(sheetContext).pop('rename'),
              ),
              const SizedBox(height: SadafSpace.s2),
              SadafButton(
                label: 'پنهان کردن',
                kind: SadafButtonKind.text,
                onTap: () => Navigator.of(sheetContext).pop('hide'),
              ),
            ],
          ),
        ),
      ),
    );
    final newName = controller.text;
    controller.dispose();
    if (!mounted) return;
    if (action == 'rename') {
      await _service.categories.rename(category.id, newName);
      if (mounted) showSadafToast(context, message: 'نام دسته عوض شد');
    } else if (action == 'hide') {
      await _service.categories.setHidden(category.id, true);
      if (mounted) {
        showSadafToast(context, message: 'دسته پنهان شد؛ سابقه‌اش می‌ماند');
      }
    } else {
      return;
    }
    await _loadCategories();
  }

  Future<void> _saveReason() async {
    await _service.setReason(_tx.id, _reason.text);
    await _refreshTx();
    if (mounted) showSadafToast(context, message: 'دلیل ثبت شد');
  }

  Future<void> _unmarkTransfer() async {
    await _service.unmarkInternalTransfer(_tx.id);
    await _refreshTx();
    if (mounted) {
      showSadafToast(
        context,
        message: 'دیگر انتقال داخلی نیست و در درآمد و هزینه شمرده می‌شود',
      );
    }
  }

  String get _typeLabel => switch (_tx.typeHint) {
    'salary' => 'واریز حقوق',
    'pension' => 'واریز مستمری',
    'dividend' => 'سود سهام',
    'purchase' => 'خرید فروشگاهی',
    'internetPurchase' => 'خرید اینترنتی',
    'transfer' => 'انتقال',
    'fee' => 'کارمزد',
    'deposit' => 'واریز',
    'withdrawal' => 'برداشت',
    _ => _isCredit ? 'واریز بانکی' : 'برداشت بانکی',
  };

  @override
  Widget build(BuildContext context) {
    final hidden = hideAmountsSetting.value;
    final tail = widget.initial.account.accountTail;
    final kinds = _isCredit
        ? [CategoryKind.income, CategoryKind.neutral]
        : [CategoryKind.expense, CategoryKind.neutral];
    final picker = [
      for (final category in _categories)
        if (kinds.contains(categoryKindOf(category.kind)) &&
            category.id != internalTransferCategoryId)
          category,
    ];
    final currentCategory = _categories
        .where((c) => c.id == _tx.categoryId)
        .firstOrNull;
    final shown = _allCategories ? picker : picker.take(8).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SadafSpace.s4,
        0,
        SadafSpace.s4,
        SadafSpace.s5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: _isCredit && !_isInternal
                    ? SadafColor.posSoft
                    : SadafColor.accentSoft,
                borderRadius: BorderRadius.circular(SadafRadius.md),
              ),
              child: Icon(
                _isInternal
                    ? Icons.swap_horiz
                    : _isCredit
                    ? Icons.arrow_downward
                    : Icons.arrow_upward,
                color: _isCredit && !_isInternal
                    ? SadafColor.pos
                    : SadafColor.accentText,
              ),
            ),
          ),
          const SizedBox(height: SadafSpace.s3),
          Center(
            child: SadafAmount(
              rial: _isCredit ? _tx.amountRial : -_tx.amountRial,
              hidden: hidden,
              showPlus: _isCredit,
              size: SadafType.hero,
              color: _isCredit && !_isInternal
                  ? SadafColor.pos
                  : SadafColor.ink,
            ),
          ),
          Center(
            child: Text(
              'تومان · ${_isInternal ? 'انتقال' : transactionTitle(_tx)}',
              style: sadafText(
                SadafType.body,
                FontWeight.w500,
                SadafColor.ink2,
              ),
            ),
          ),
          const SizedBox(height: SadafSpace.s2),
          Center(
            child: KeyedSubtree(
              key: _tagKey,
              child: SadafTag(
                label: _isInternal
                    ? 'انتقال داخلی'
                    : (currentCategory?.name ?? 'بدون دسته'),
                tone: _isInternal ? SadafTone.normal : SadafTone.warn,
              ),
            ),
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafFactList(
            facts: [
              (
                'حساب',
                '${widget.initial.bank.name}${tail == null ? '' : ' •••• ${toPersianDigits(tail)}'}',
              ),
              (
                'تاریخ و ساعت',
                // RLM keeps the leading Jalali day first in RTL.
                '‏${jalaliDateTimeLabel(_tx.inTextAt ?? _tx.occurredAt)}',
              ),
              if (_tx.balanceRial != null)
                (
                  'مانده پس از تراکنش',
                  hidden
                      ? '•••••• تومان'
                      : '${formatToman(_tx.balanceRial!)} تومان',
                ),
              if (_tx.channel != null && _tx.channel!.trim().isNotEmpty)
                ('کانال', _tx.channel!.trim()),
              ('نوع', _typeLabel),
              if (_tx.merchant != null && _tx.merchant!.trim().isNotEmpty)
                ('فروشنده', _tx.merchant!.trim()),
              if (_tx.description != null && _tx.description!.trim().isNotEmpty)
                ('توضیح پیامک', _tx.description!.trim()),
              if ((_tx.feeRial ?? 0) > 0)
                (
                  'کارمزد',
                  hidden
                      ? '•••••• تومان'
                      : '${formatToman(_tx.feeRial!)} تومان',
                ),
            ],
          ),
          if (_isInternal) ...[
            const SizedBox(height: SadafSpace.s4),
            const SadafBanner(
              text: 'این جابه‌جایی بین حساب‌های خودتان است و در درآمد و هزینه شمرده نمی‌شود',
              icon: Icons.swap_horiz,
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'انتقال داخلی نیست',
              kind: SadafButtonKind.secondary,
              onTap: _busy ? null : _unmarkTransfer,
            ),
          ] else ...[
            SadafSectionTitle(
              'دسته',
              actionLabel: 'ویرایش دسته‌ها',
              onAction: () => _editCategories(picker),
            ),
            if (_suggestion != null && _tx.categoryId == null) ...[
              SadafBanner(
                text: 'پیشنهاد: ${_suggestion!.name}',
                icon: Icons.check,
                onTap: _busy ? null : () => _pickCategory(_suggestion),
              ),
              const SizedBox(height: SadafSpace.s3),
            ],
            Wrap(
              spacing: SadafSpace.s2,
              runSpacing: SadafSpace.s2,
              children: [
                SadafChip(
                  label: 'بدون دسته',
                  selected: _tx.categoryId == null,
                  onTap: _busy ? null : () => _pickCategory(null),
                ),
                for (final category in shown)
                  Semantics(
                    customSemanticsActions: {
                      const CustomSemanticsAction(
                        label: 'تغییر نام یا پنهان کردن دسته',
                      ): () =>
                          _editCategory(category),
                    },
                    // Audit R-096 L-13: long-press lives on the
                    // chip's pressable, so F2/context-menu (and
                    // right-click via onSecondaryTap below) reach
                    // the same edit action as touch long-press.
                    child: GestureDetector(
                      onSecondaryTap: () => _editCategory(category),
                      child: KeyedSubtree(
                        key: _chipKeys.putIfAbsent(category.id, GlobalKey.new),
                        child: SadafChip(
                          label: category.name,
                          selected: _tx.categoryId == category.id,
                          onTap: _busy ? null : () => _pickCategory(category),
                          onLongPress: () => _editCategory(category),
                        ),
                      ),
                    ),
                  ),
                if (!_allCategories && picker.length > shown.length)
                  SadafChip(
                    label: 'بیشتر…',
                    selected: false,
                    onTap: () => setState(() => _allCategories = true),
                  ),
                SadafChip(
                  label: 'دسته تازه',
                  selected: false,
                  onTap: _busy ? null : _addCategory,
                ),
              ],
            ),
          ],
          const SadafSectionTitle('دلیل'),
          Wrap(
            spacing: SadafSpace.s2,
            runSpacing: SadafSpace.s2,
            children: [
              for (final reason in predefinedReasons)
                SadafChip(
                  label: reason,
                  selected: _reason.text.trim() == reason,
                  onTap: () => setState(() => _reason.text = reason),
                ),
            ],
          ),
          const SizedBox(height: SadafSpace.s3),
          SadafField(
            label: '',
            controller: _reason,
            hint: 'دلیل خودتان را بنویسید',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: SadafSpace.s3),
          SadafButton(label: 'ثبت دلیل', onTap: _saveReason),
          if (!_isInternal && _tx.source != 'adjustment') ...[
            const SadafSectionTitle('پیوند دفترچه'),
            if (_linked.isLinked) ...[
              SadafBanner(
                text:
                    'به ${_linked.kindLabel} «${_linked.title}» پیوند خورده است',
                icon: Icons.link,
              ),
              const SizedBox(height: SadafSpace.s3),
              SadafButton(
                label: 'برداشتن پیوند',
                kind: SadafButtonKind.secondary,
                onTap: _busy ? null : _unlink,
              ),
            ] else ...[
              for (final suggestion in _linkSuggestions) ...[
                LinkSuggestionCard(
                  suggestion: suggestion,
                  onConfirm: () async {
                    await _linking.confirm(suggestion);
                    if (context.mounted) {
                      showSadafToast(context, message: 'پیوند ثبت شد');
                    }
                    await _refreshTx();
                    await _loadLinking();
                  },
                  onReject: () async {
                    await _linking.reject(suggestion);
                    await _loadLinking();
                  },
                ),
                const SizedBox(height: SadafSpace.s3),
              ],
              SadafButton(
                label: 'پیوند دستی به بدهی، قسط، چک یا قبض',
                kind: SadafButtonKind.secondary,
                onTap: _busy ? null : _manualLink,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Flying chip clone for the chip-flight motion.
class _FlyingChip extends StatefulWidget {
  const _FlyingChip({
    required this.label,
    required this.from,
    required this.to,
    required this.onDone,
  });
  final String label;
  final Rect from;
  final Rect? Function() to;
  final VoidCallback onDone;
  @override
  State<_FlyingChip> createState() => _FlyingChipState();
}

class _FlyingChipState extends State<_FlyingChip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  )..forward().whenComplete(widget.onDone);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.to() ?? widget.from;
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final t = Curves.easeInOut.transform(_c.value);
        final pos = Offset.lerp(widget.from.center, target.center, t)!;
        final arc = Offset(0, -48 * math.sin(math.pi * t));
        return Positioned(
          left: pos.dx + arc.dx - 40,
          top: pos.dy + arc.dy - 20,
          child: IgnorePointer(
            child: Opacity(
              opacity: (1 - t * 0.35).clamp(0, 1),
              child: SadafChip(
                label: widget.label,
                selected: true,
                onTap: null,
              ),
            ),
          ),
        );
      },
    );
  }
}
