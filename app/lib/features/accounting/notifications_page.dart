/// Notifications centre (H06), Sadaf Phase 2 Stage 4 (R-092).
///
/// Everything here is real: SMS senders waiting for approval,
/// open balance discrepancies, due reminders, link suggestions,
/// due debts/checks and the newest recorded transactions.
/// Attention rows are aggregated by kind as in the prototype;
/// tapping one opens the page that holds the per-item detail
/// (senders, discrepancy review, reminders, obligations).
/// Link-suggestion cards keep their confirm/reject choices;
/// nothing links without the owner's tap.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import '../notebook/link_suggestions_ui.dart';
import '../notebook/obligations.dart';
import '../notebook/obligations_page.dart';
import '../notebook/reminders.dart';
import '../notebook/reminders_page.dart';
import '../notebook/transaction_linking.dart';
import 'discrepancy_page.dart';
import 'reconciliation.dart';
import 'sender_approval.dart';
import 'senders_page.dart';
import 'transactions.dart';
import 'transactions_page.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, this.database});

  /// Encrypted database opened at unlock; null in sample tests.
  final LocketDatabase? database;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<SenderReview> _pending = const [];
  List<DiscrepancyReview> _openDiscrepancies = const [];
  List<ReminderEntry> _dueReminders = const [];
  List<ObligationEntry> _dueObligations = const [];
  List<TxRow> _recent = const [];
  List<LinkSuggestion> _linkSuggestions = const [];
  bool _loaded = false;
  bool _failed = false;
  final _linkKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = widget.database;
    if (db == null) {
      setState(() => _loaded = true);
      return;
    }
    try {
      await _loadInner(db);
    } catch (_) {
      // Audit R-096 L-30: retry state, not endless skeleton.
      if (mounted) {
        setState(() {
          _loaded = true;
          _failed = true;
        });
      }
    }
  }

  Future<void> _loadInner(LocketDatabase db) async {
    final review = await SenderApprovalService(db).review();
    final discrepancies = await ReconciliationService(db).review();
    final recent = await TransactionsService(db)
        .page(const TxFilter(), limit: 10, suggest: false);
    final reminderGroups = await RemindersService(db).grouped();
    final obligations = await ObligationsService(db).list();
    final linkSuggestions = await TransactionLinkingService(db)
        .suggestions(limit: 1000);
    final linkedReminderIds = {
      for (final item in obligations) item.obligation.reminderId,
    };
    if (!mounted) return;
    setState(() {
      _pending = review[SenderStatus.pending] ?? const [];
      _openDiscrepancies = [
        for (final item in discrepancies)
          if (item.discrepancy.status == 'open') item,
      ];
      _recent = recent;
      _dueReminders = [
        ...?reminderGroups[ReminderGroup.overdue],
        ...?reminderGroups[ReminderGroup.today],
      ].where((e) => !linkedReminderIds.contains(e.reminder.id)).toList();
      _dueObligations = [
        for (final item in obligations)
          if (!item.isSettled &&
              !item.isReturned &&
              (item.isBounced ||
                  (item.daysUntilDue != null && item.daysUntilDue! <= 7)))
            item,
      ];
      _linkSuggestions = linkSuggestions;
      _loaded = true;
      _failed = false;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(SadafPageRoute<void>(builder: (_) => page));
    await _load();
  }

  String _count(int n) => toPersianDigits('$n');

  @override
  Widget build(BuildContext context) {
    // One count per item needing attention: a link suggestion
    // for an already-listed due reminder/obligation is the same
    // item, not a second alert.
    final dueReminderIds = {for (final e in _dueReminders) e.reminder.id};
    final dueObligationIds = {for (final e in _dueObligations) e.obligation.id};
    final extraSuggestions = _linkSuggestions
        .where(
          (s) =>
              !dueReminderIds.contains(s.targetId) &&
              !dueObligationIds.contains(s.targetId),
        )
        .length;
    final alerts =
        _pending.length +
        _openDiscrepancies.length +
        _dueReminders.length +
        _dueObligations.length +
        extraSuggestions;
    final empty =
        _pending.isEmpty &&
        _openDiscrepancies.isEmpty &&
        _dueReminders.isEmpty &&
        _dueObligations.isEmpty &&
        _linkSuggestions.isEmpty &&
        _recent.isEmpty;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                Row(
                  children: [
                    SadafIconButton(
                      icon: Icons.chevron_left,
                      label: 'بازگشت',
                      glass: true,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: SadafSpace.s3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            alerts == 0
                                ? 'موردی نیازمند توجه نیست'
                                : '${_count(alerts)} مورد نیازمند توجه',
                            style: SadafType.style(
                              SadafType.cap,
                              FontWeight.w500,
                              color: SadafColor.ink2,
                            ),
                          ),
                          Text(
                            'اعلان‌ها',
                            style: SadafType.style(
                              SadafType.h,
                              FontWeight.w800,
                              color: SadafColor.ink,
                              height: SadafType.lhTight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: SadafSpace.s4),
                if (!_loaded)
                  const SadafSkeleton(bars: 5, barHeight: 72)
                else if (_failed)
                  SadafErrorState(
                    onRetry: () {
                      setState(() {
                        _loaded = false;
                        _failed = false;
                      });
                      _load();
                    },
                  )
                else if (empty)
                  const SadafEmptyState(
                    icon: Icons.notifications_none_outlined,
                    message:
                        'اعلانی نیست؛ فرستنده تازه، مغایرت موجودی، '
                        'یادآوری سررسیدشده و تراکنش‌های ثبت‌شده '
                        'اینجا دیده می‌شوند.',
                  )
                else ...[
                  if (alerts > 0) ...[
                    _sectionTitle('نیازمند توجه'),
                    SadafList(
                      children: [
                        if (_pending.isNotEmpty)
                          SadafRow(
                            title: 'فرستنده پیامک جدید',
                            caption: 'برای شروع ردیابی، تأیید شما لازم است',
                            icon: Icons.mark_email_unread_outlined,
                            showChevron: true,
                            onTap: () => _open(
                              SmsSendersPage(database: widget.database),
                            ),
                          ),
                        if (_openDiscrepancies.isNotEmpty)
                          SadafRow(
                            title: 'مغایرت موجودی',
                            caption:
                                '${_count(_openDiscrepancies.length)} مورد نیازمند بررسی شماست',
                            icon: Icons.warning_amber_outlined,
                            tone: SadafTone.warn,
                            showChevron: true,
                            onTap: () => _open(
                              DiscrepancyPage(database: widget.database),
                            ),
                          ),
                        if (_dueReminders.isNotEmpty)
                          SadafRow(
                            title: 'یادآوری سررسیدشده',
                            caption:
                                '${_count(_dueReminders.length)} یادآوری امروز یا عقب‌افتاده داری',
                            icon: Icons.schedule_outlined,
                            tone: SadafTone.warn,
                            showChevron: true,
                            onTap: () =>
                                _open(RemindersPage(database: widget.database)),
                          ),
                        if (_linkSuggestions.isNotEmpty)
                          SadafRow(
                            title: 'پیشنهاد پیوند تراکنش',
                            caption:
                                '${_count(_linkSuggestions.length)} تراکنش شبیه قسط یا بدهی است؛ تأیید شما لازم است',
                            icon: Icons.link_outlined,
                            tone: SadafTone.pos,
                            showChevron: true,
                            onTap: () {
                              final target = _linkKey.currentContext;
                              if (target != null) {
                                Scrollable.ensureVisible(
                                  target,
                                  duration: const Duration(milliseconds: 380),
                                  curve: Curves.easeOutCubic,
                                );
                              }
                            },
                          ),
                        if (_dueObligations.isNotEmpty)
                          SadafRow(
                            title: 'سررسید بدهی و چک',
                            caption:
                                '${_count(_dueObligations.length)} مورد عقب‌افتاده یا نزدیک سررسید داری',
                            icon: Icons.receipt_long_outlined,
                            tone: SadafTone.neg,
                            showChevron: true,
                            onTap: () => _open(
                              ObligationsPage(database: widget.database),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (_linkSuggestions.isNotEmpty) ...[
                    _sectionTitle('پیشنهاد پیوند', key: _linkKey),
                    for (final suggestion in _linkSuggestions.take(20)) ...[
                      LinkSuggestionCard(
                        suggestion: suggestion,
                        onConfirm: () async {
                          final db = widget.database;
                          if (db == null) return;
                          await TransactionLinkingService(db)
                              .confirm(suggestion);
                          if (context.mounted) {
                            showSadafToast(context, message: 'پیوند ثبت شد');
                          }
                          await _load();
                        },
                        onReject: () async {
                          final db = widget.database;
                          if (db == null) return;
                          await TransactionLinkingService(db)
                              .reject(suggestion);
                          await _load();
                        },
                      ),
                      const SizedBox(height: SadafSpace.s3),
                    ],
                  ],
                  if (_recent.isNotEmpty) ...[
                    _sectionTitle('تراکنش‌های اخیر'),
                    SadafList(
                      children: [
                        for (final row in _recent)
                          SadafRow(
                            title: row.title,
                            caption:
                                '${row.bank.name} · '
                                '${jalaliDayLabel(row.effectiveAt)}'
                                '${row.tx.reason == null ? '، دلیل ثبت نشده' : ''}',
                            icon: row.isCredit
                                ? Icons.arrow_downward
                                : Icons.arrow_upward,
                            tone: row.isCredit
                                ? SadafTone.pos
                                : SadafTone.normal,
                            trailing: Text(
                              hideAmountsSetting.value
                                  ? '••••••'
                                  : formatToman(
                                      row.signedRial,
                                      showPlus: row.isCredit,
                                    ),
                              style: SadafType.style(
                                SadafType.body,
                                FontWeight.w700,
                                color: row.isCredit
                                    ? SadafColor.pos
                                    : SadafColor.ink,
                              ),
                            ),
                            onTap: () async {
                              final db = widget.database;
                              if (db == null) return;
                              await showTransactionDetail(
                                context,
                                database: db,
                                row: row,
                              );
                              await _load();
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String text, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.only(top: SadafSpace.s5, bottom: SadafSpace.s3),
    child: Text(
      text,
      style: SadafType.style(
        SadafType.title,
        FontWeight.w800,
        color: SadafColor.ink,
      ),
    ),
  );
}
