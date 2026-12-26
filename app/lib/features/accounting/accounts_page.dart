/// Accounts (C01-C03), Sadaf Phase 2 Stage 5 (R-092).
///
/// Layout per prototype/redesign + SCREENS.md C01: header (eye,
/// bell), segments کارت‌ها/تراکنش‌ها/گزارش, sender and discrepancy
/// banners, total line, wallet card stack (fan drag, tap morphs
/// to the account page), hidden accounts, recent transactions.
/// Card settings (C02) and the bank picker (C03) are Sadaf
/// sheets. All data is real (exact Rial, integer Toman at
/// display, masked tail only); hidden amounts are dots, never
/// blur. Logic (accounts service, reconciliation, sender
/// approval) is untouched.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/sample_state.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/bank_card_stack.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import 'accounts.dart';
import 'banks.dart';
import 'discrepancy_page.dart';
import 'monthly_report_page.dart';
import 'notifications_page.dart';
import 'senders_page.dart';
import 'sms_inbox.dart';
import 'transactions.dart';
import 'transactions_page.dart';

class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key, this.database});

  final LocketDatabase? database;

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  /// 0 cards, 1 transactions, 2 monthly report (C01 segments).
  int _segment = 0;
  bool _refreshing = false;
  Stream<AccountingSnapshot>? _stream;

  AccountsService? get _service =>
      widget.database == null ? null : AccountsService(widget.database!);

  @override
  void didUpdateWidget(AccountsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.database != widget.database) _stream = null;
  }

  void _push(Widget page) =>
      Navigator.of(context).push(SadafPageRoute<void>(builder: (_) => page));

  Future<void> _refresh() async {
    final service = _service;
    if (service == null || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      final open = await service.refresh();
      if (!mounted) return;
      showSadafToast(
        context,
        message: open == 0
            ? 'موجودی‌ها با پیامک‌های بانکی تطبیق داده شدند'
            : 'تطبیق انجام شد؛ ${faNum(open)} مغایرت نیازمند بررسی است',
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => RefreshIndicator(
        onRefresh: _refresh,
        color: SadafColor.accent,
        displacement: 28,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 16, 16, wide ? 32 : 110),
          children: [
            _header(hidden),
            const SizedBox(height: SadafSpace.s4),
            SadafSegmented(
              labels: const ['کارت‌ها', 'تراکنش‌ها', 'گزارش'],
              selectedIndex: _segment,
              onSelected: (i) => setState(() => _segment = i),
            ),
            const SizedBox(height: SadafSpace.s4),
            ..._body(hidden),
          ],
        ),
      ),
    );
  }

  Widget _header(bool hidden) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            'حساب‌ها',
            style: sadafText(SadafType.h, FontWeight.w800),
          ),
        ),
      ),
      SadafIconButton(
        icon: hidden
            ? Icons.visibility_off_outlined
            : Icons.visibility_outlined,
        label: hidden ? 'نمایش مبالغ' : 'پنهان کردن مبالغ',
        glass: true,
        onTap: () {
          SadafHaptic.tick();
          hideAmountsSetting.value = !hidden;
        },
      ),
      const SizedBox(width: SadafSpace.s2),
      AnimatedBuilder(
        animation: Listenable.merge([
          pendingSmsSenders,
          openDiscrepancies,
          dueReminders,
          dueObligations,
          linkSuggestions,
        ]),
        builder: (context, _) => SadafIconButton(
          icon: Icons.notifications_outlined,
          label: 'اعلان‌ها',
          badge: accountingAlertCount,
          glass: true,
          onTap: () => _push(NotificationsPage(database: widget.database)),
        ),
      ),
    ],
  );

  List<Widget> _body(bool hidden) {
    final service = _service;
    if (_segment == 1) {
      return [
        if (widget.database == null)
          const SadafEmptyState(
            icon: Icons.receipt_long_outlined,
            message: 'برای دیدن تراکنش‌ها، اول قفل برنامه را باز کنید.',
          )
        else
          TransactionsView(database: widget.database!),
      ];
    }
    if (_segment == 2) {
      return [MonthlyReportView(database: widget.database)];
    }
    if (service == null) return [_emptyState(pending: 0)];
    return [
      StreamBuilder<AccountingSnapshot>(
        stream: _stream ??= service.watch(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return SadafErrorState(
              onRetry: () => setState(() => _stream = null),
            );
          }
          final data = snapshot.data;
          if (data == null) {
            return const SadafSkeleton(bars: 3, barHeight: 92);
          }
          return _cards(context, data, hidden);
        },
      ),
    ];
  }

  Widget _cards(BuildContext context, AccountingSnapshot data, bool hidden) {
    final openDiscrepancies = [
      for (final v in [...data.visible, ...data.hidden]) v.openDiscrepancies,
    ].fold<int>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.pendingSenders > 0) ...[
          SadafBanner(
            text: 'فرستنده پیامک تازه‌ای در انتظار تأیید است',
            icon: Icons.mark_email_unread_outlined,
            onTap: () => _push(SmsSendersPage(database: widget.database)),
          ),
          const SizedBox(height: SadafSpace.s3),
        ],
        if (openDiscrepancies > 0) ...[
          SadafBanner(
            text: '${faNum(openDiscrepancies)} مغایرت نیازمند بررسی',
            icon: Icons.warning_amber_outlined,
            tone: SadafTone.warn,
            onTap: () => _push(DiscrepancyPage(database: widget.database)),
          ),
          const SizedBox(height: SadafSpace.s3),
        ],
        if (!data.hasAccounts)
          _emptyState(pending: data.pendingSenders)
        else ...[
          Center(
            child: Text(
              'مجموع موجودی ${faNum(data.countedAccounts)} حساب: '
              '${hidden ? '••••••' : formatToman(data.totalRial)} تومان',
              textAlign: TextAlign.center,
              style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
            ),
          ),
          const SizedBox(height: SadafSpace.s3),
          if (data.visible.isNotEmpty) ...[
            SadafBankCardStack(
              cards: [
                for (final view in data.visible)
                  Hero(
                    tag: 'bank-card-${view.account.id}',
                    flightShuttleBuilder: _cardFlight,
                    child: _bankCard(view, hidden),
                  ),
              ],
              onTapCard: (i) => _openAccount(data.visible[i]),
            ),
            if (data.visible.length > 1)
              Padding(
                padding: const EdgeInsets.only(top: SadafSpace.s3),
                child: Text(
                  'برای باز شدن کارت‌ها، دسته را پایین بکش',
                  textAlign: TextAlign.center,
                  style: sadafText(
                    SadafType.cap,
                    FontWeight.w500,
                    SadafColor.ink2,
                  ),
                ),
              ),
          ],
          if (data.recent.isNotEmpty) ...[
            SadafSectionTitle(
              'تراکنش‌های اخیر',
              actionLabel: 'همه',
              onAction: () => setState(() => _segment = 1),
            ),
            RecentTransactionsCard(
              items: data.recent.take(3).toList(),
              hidden: hidden,
              onTapItem: _openRecent,
            ),
          ],
          if (data.hidden.isNotEmpty) ...[
            const SadafSectionTitle('حساب‌های پنهان'),
            SadafList(
              children: [
                for (final view in data.hidden)
                  SadafRow(
                    title: view.title,
                    caption: hidden ? 'حساب ••••' : view.tailLine,
                    icon: Icons.account_balance_outlined,
                    trailing: Semantics(
                      button: true,
                      label: 'نمایش ${view.title}',
                      child: GestureDetector(
                        onTap: () =>
                            _service?.setHidden(view.account.id, false),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: SadafSpace.s2,
                            vertical: SadafSpace.s2,
                          ),
                          child: Text(
                            'نمایش',
                            style: sadafText(
                              SadafType.sm,
                              FontWeight.w700,
                              SadafColor.accentText,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ],
    );
  }

  /// Card-to-account morph (MOTION.md #3): the card travels to
  /// the account page header with the morph spring; reduced
  /// motion cross-cuts (Hero flight is skipped by duration 0
  /// through the route transition).
  Widget _cardFlight(
    BuildContext context,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext fromContext,
    BuildContext toContext,
  ) {
    final to = toContext.widget as Hero;
    if (sadafReduceMotion(context)) return to.child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: const Cubic(0.32, 0.72, 0, 1),
      reverseCurve: const Cubic(0.32, 0.72, 0, 1),
    );
    return AnimatedBuilder(
      animation: curved,
      builder: (_, child) => Opacity(
        opacity: (0.35 + 0.65 * curved.value).clamp(0, 1),
        child: child,
      ),
      child: to.child,
    );
  }

  Widget _bankCard(AccountView view, bool hidden) => SadafBankCard(
    bankName: view.title,
    figure: view.hasBalance
        ? formatToman(view.balanceRial)
        : 'هنوز مانده‌ای از بانک نرسیده است',
    maskedTail: hidden
        ? '•••• ••••'
        : '•••• ${toPersianDigits(view.account.accountTail ?? '••••')}',
    gradient: bankCardGradient(view.bank.color),
    mark: _bankMark(view.bank),
    hidden: hidden,
    unit: view.hasBalance,
  );

  /// White circle with the bank initial (prototype mark).
  Widget _bankMark(BankInfo bank) => Container(
    width: 30,
    height: 30,
    decoration: const BoxDecoration(
      color: SadafColor.on,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: Text(
      bank.monogram,
      style: sadafText(
        SadafType.body,
        FontWeight.w800,
        bankCardGradient(bank.color).last,
      ),
    ),
  );

  Widget _emptyState({required int pending}) => Padding(
    padding: const EdgeInsets.only(top: SadafSpace.s6),
    child: SadafEmptyState(
      icon: Icons.account_balance_wallet_outlined,
      message: pending > 0
          ? 'فرستنده پیامک تازه‌ای در انتظار تأیید است. '
                'پیامک‌های بانکی سه ماه گذشته خوانده می‌شوند؛ '
                'فرستنده هر بانک را یک بار تأیید می‌کنید و بعد '
                'کارت حساب و تراکنش‌ها خودکار اینجا می‌آیند.'
          : 'پیامک‌های بانکی سه ماه گذشته خوانده می‌شوند؛ '
                'فرستنده هر بانک را یک بار تأیید می‌کنید و بعد '
                'کارت حساب و تراکنش‌ها خودکار اینجا می‌آیند.',
      actionLabel: 'فرستنده‌های پیامک',
      onAction: () => _push(SmsSendersPage(database: widget.database)),
    ),
  );

  Future<void> _openRecent(RecentTransaction item) async {
    final db = widget.database;
    if (db == null) return;
    await showTransactionDetail(
      context,
      database: db,
      row: TxRow(
        tx: item.transaction,
        account: item.account.account,
        bank: item.account.bank,
      ),
    );
  }

  void _openAccount(AccountView view) {
    Navigator.of(context).push(
      SadafPageRoute<void>(
        builder: (_) => _AccountPage(
          view: view,
          database: widget.database,
          onRefresh: _refresh,
          refreshing: () => _refreshing,
          onCardSettings: () => _cardSettings(view),
          cardBuilder: (hidden) => _bankCard(view, hidden),
        ),
      ),
    );
  }

  /// Card settings sheet (C02); every change persists at once.
  void _cardSettings(AccountView view) {
    final service = _service;
    if (service == null) return;
    var notify = view.account.notifyTransactions;
    var counted = view.account.countedInTotal;
    var hiddenCard = view.account.hidden;
    final nameController = TextEditingController(
      text: view.account.displayName ?? '',
    );
    showSadafSheet<void>(
      context,
      semanticLabel: 'تنظیمات کارت',
      child: StatefulBuilder(
        builder: (sheetContext, setSheet) => Padding(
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
                'تنظیمات ${view.title}',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafField(
                label: 'نام کارت',
                controller: nameController,
                hint: view.bank.name,
              ),
              const SizedBox(height: SadafSpace.s3),
              SadafButton(
                label: 'ذخیره نام',
                kind: SadafButtonKind.secondary,
                onTap: () {
                  service.rename(view.account.id, nameController.text);
                  Navigator.of(sheetContext).pop();
                },
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafList(
                children: [
                  SadafRow(
                    title: 'بانک این حساب',
                    caption: view.bank.name,
                    icon: Icons.account_balance_outlined,
                    showChevron: true,
                    onTap: () async {
                      final picked = await _pickBank(
                        sheetContext,
                        current: view.account.bank,
                      );
                      if (picked != null && picked != view.account.bank) {
                        await service.assignBank(view.account.id, picked);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                        }
                      }
                    },
                  ),
                  _switchRow(
                    title: 'اعلان تراکنش',
                    caption: 'برای هر پیامک تازه',
                    icon: Icons.notifications_outlined,
                    value: notify,
                    onChanged: (v) {
                      setSheet(() => notify = v);
                      service
                          .setNotify(view.account.id, v)
                          .then((_) => syncReceiverPrefs(widget.database));
                    },
                  ),
                  _switchRow(
                    title: 'شمارش در موجودی کل',
                    icon: Icons.bar_chart_outlined,
                    value: counted,
                    onChanged: (v) {
                      setSheet(() => counted = v);
                      service.setCountedInTotal(view.account.id, v);
                    },
                  ),
                  _switchRow(
                    title: 'پنهان کردن حساب',
                    caption: 'از فهرست و موجودی کل کنار می‌رود',
                    icon: Icons.visibility_off_outlined,
                    value: hiddenCard,
                    onChanged: (v) {
                      setSheet(() => hiddenCard = v);
                      service.setHidden(view.account.id, v);
                      if (v && mounted) {
                        showSadafToast(
                          context,
                          message: 'حساب پنهان شد',
                          actionLabel: 'واگردانی',
                          onAction: () =>
                              service.setHidden(view.account.id, false),
                        );
                      }
                    },
                  ),
                  SadafRow(
                    title: 'مشاهده تراکنش‌ها',
                    icon: Icons.receipt_long_outlined,
                    showChevron: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      // Card settings opens from the account page;
                      // pop it too so the transactions segment is
                      // actually visible.
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                      setState(() => _segment = 1);
                    },
                  ),
                  SadafRow(
                    title: 'فرستنده پیامک',
                    caption: view.account.senderId == null
                        ? 'پیوند فرستنده ثبت نشده است'
                        : 'فرستنده: ${view.account.senderId}',
                    icon: Icons.sms_outlined,
                    showChevron: true,
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      _push(SmsSendersPage(database: widget.database));
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _switchRow({
    required String title,
    String? caption,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => SadafRow(
    title: title,
    caption: caption,
    icon: icon,
    trailing: SadafSwitch(value: value, onChanged: onChanged, label: title),
    onTap: () => onChanged(!value),
  );

  /// Bank picker sheet (C03): the full registry, current marked.
  Future<String?> _pickBank(BuildContext context, {required String current}) {
    return showSadafSheet<String>(
      context,
      semanticLabel: 'انتخاب بانک',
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
              'این حساب مال کدام بانک است؟',
              style: sadafText(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafList(
              children: [
                for (final bank in bankRegistry.values)
                  SadafRow(
                    title: bank.name,
                    icon: Icons.account_balance_outlined,
                    trailing: bank.id == current
                        ? const Icon(Icons.check, color: SadafColor.accent)
                        : null,
                    onTap: () => Navigator.of(context).pop(bank.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Account page (C01): the card morphs into the header, details
/// rise in; hide/refresh buttons, gear opens card settings,
/// then this account's transactions.
class _AccountPage extends StatelessWidget {
  const _AccountPage({
    required this.view,
    required this.database,
    required this.onRefresh,
    required this.refreshing,
    required this.onCardSettings,
    required this.cardBuilder,
  });
  final AccountView view;
  final LocketDatabase? database;
  final Future<void> Function() onRefresh;
  final bool Function() refreshing;
  final VoidCallback onCardSettings;
  final Widget Function(bool hidden) cardBuilder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) {
        final updated = view.account.lastBalanceAt;
        return SadafPage(
          title: view.title,
          actions: [
            SadafIconButton(
              icon: Icons.settings_outlined,
              label: 'تنظیمات کارت',
              glass: true,
              onTap: onCardSettings,
            ),
          ],
          children: [
            Hero(
              tag: 'bank-card-${view.account.id}',
              child: cardBuilder(hidden),
            ),
            const SizedBox(height: SadafSpace.s3),
            _RiseIn(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    updated == null
                        ? 'آخرین به‌روزرسانی: نامشخص'
                        : 'آخرین به‌روزرسانی: ${jalaliDateTimeLabel(updated)}',
                    textAlign: TextAlign.center,
                    style: sadafText(
                      SadafType.cap,
                      FontWeight.w500,
                      SadafColor.ink2,
                    ),
                  ),
                  if (view.openDiscrepancies > 0) ...[
                    const SizedBox(height: SadafSpace.s3),
                    SadafBanner(
                      text:
                          '${faNum(view.openDiscrepancies)} مغایرت نیازمند بررسی',
                      icon: Icons.warning_amber_outlined,
                      tone: SadafTone.warn,
                      onTap: () => Navigator.of(context).push(
                        SadafPageRoute<void>(
                          builder: (_) => DiscrepancyPage(database: database),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: SadafSpace.s4),
                  Row(
                    children: [
                      Expanded(
                        child: SadafButton(
                          label: hidden ? 'نمایش موجودی' : 'پنهان کردن موجودی',
                          kind: SadafButtonKind.secondary,
                          icon: hidden
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          onTap: () => hideAmountsSetting.value = !hidden,
                        ),
                      ),
                      const SizedBox(width: SadafSpace.s3),
                      Expanded(
                        child: SadafButton(
                          label: 'به‌روزرسانی',
                          kind: SadafButtonKind.secondary,
                          icon: Icons.refresh,
                          loading: refreshing(),
                          onTap: onRefresh,
                        ),
                      ),
                    ],
                  ),
                  const SadafSectionTitle('مشاهده تراکنش‌ها'),
                  if (view.recent.isEmpty)
                    const SadafEmptyState(
                      icon: Icons.receipt_long_outlined,
                      message: 'هنوز تراکنشی برای این حساب نیست',
                    )
                  else
                    SadafList(
                      children: [
                        for (final tx in view.recent)
                          SadafTxRow(
                            title: transactionTitle(tx),
                            caption:
                                '${view.bank.name} · '
                                '${_whenLabel(tx.inTextAt ?? tx.occurredAt)}',
                            signedRial: tx.direction == 'credit'
                                ? tx.amountRial
                                : -tx.amountRial,
                            isCredit: tx.direction == 'credit',
                            isInternal: tx.transferGroupId != null,
                            hidden: hidden,
                            onTap: database == null
                                ? null
                                : () => showTransactionDetail(
                                    context,
                                    database: database!,
                                    row: TxRow(
                                      tx: tx,
                                      account: view.account,
                                      bank: view.bank,
                                    ),
                                  ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Details rise 48px and fade in over 380ms (MOTION.md #3).
class _RiseIn extends StatelessWidget {
  const _RiseIn({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (sadafReduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (_, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 48 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Recent real transactions list, shared by Accounts and Home.
class RecentTransactionsCard extends StatelessWidget {
  const RecentTransactionsCard({
    super.key,
    required this.items,
    required this.hidden,
    this.onTap,
    this.onTapItem,
  });

  final List<RecentTransaction> items;
  final bool hidden;
  final VoidCallback? onTap;
  final ValueChanged<RecentTransaction>? onTapItem;

  @override
  Widget build(BuildContext context) => SadafList(
    children: [
      for (final item in items)
        SadafTxRow(
          title: item.title,
          caption:
              '${item.account.bank.name} · '
              '${_whenLabel(item.transaction.inTextAt ?? item.transaction.occurredAt)}',
          signedRial: item.signedRial,
          isCredit: item.isCredit,
          isInternal: item.transaction.transferGroupId != null,
          hidden: hidden,
          onTap: onTapItem != null ? () => onTapItem!(item) : onTap,
        ),
    ],
  );
}

/// «۳ دی، ۰۹:۴۱» in Asia/Tehran wall time from a UTC instant.
String jalaliDateTimeLabel(DateTime utc) {
  final wall = utc.toUtc().add(const Duration(hours: 3, minutes: 30));
  final jalali = jalaliFromGregorian(wall);
  final hh = wall.hour.toString().padLeft(2, '0');
  final mm = wall.minute.toString().padLeft(2, '0');
  return '${toPersianDigits('${jalali.day}')} ${jalali.monthName}، '
      '${toPersianDigits('$hh:$mm')}';
}

/// «امروز، ۱۷:۴۲» / «دیروز، ۲۱:۳۰» / «۳ دی، ۱۱:۰۰» (C01 rows).
String _whenLabel(DateTime utc) {
  final wall = utc.toUtc().add(const Duration(hours: 3, minutes: 30));
  final hh = wall.hour.toString().padLeft(2, '0');
  final mm = wall.minute.toString().padLeft(2, '0');
  return '${jalaliDayLabel(utc)}، ${toPersianDigits('$hh:$mm')}';
}
