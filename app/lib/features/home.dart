/// Home (H02-H04), Sadaf Phase 2 Stage 4 (R-092).
///
/// Layout per prototype/redesign + SCREENS.md H02: header
/// (avatar, Jalali date, greeting, search, notifications),
/// glass balance hero with digit roll / frost-dots hide and a
/// real 30-day sparkline, priority deck (H03) from the real
/// attention counters, month flow tiles, recent transactions,
/// add button with the quick-actions sheet (H04). Pull down to
/// refresh. All values are real database values (exact Rial,
/// integer Toman at display); hidden amounts are dots, never
/// blur. No prototype sample text: the greeting carries no
/// invented name (the app stores no display name; the avatar
/// initial comes from the signed-in account email, or «ل»).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/db/database.dart';
import '../core/jalali.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings.dart';
import '../design/components.dart';
import '../design/figure.dart';
import '../design/motion.dart';
import '../design/priority_deck.dart';
import '../design/states.dart';
import '../design/surfaces.dart';
import '../design/toast.dart';
import '../design/tokens.dart';
import 'account/auth_page.dart';
import 'account/auth_service.dart';
import 'accounting/accounts.dart';
import 'accounting/discrepancy_page.dart';
import 'accounting/monthly_report_page.dart';
import 'accounting/notifications_page.dart';
import 'accounting/senders_page.dart';
import 'accounting/transactions.dart';
import 'accounting/transactions_page.dart';
import 'notebook/notebook_page.dart';
import 'notebook/notes.dart';
import 'notebook/obligations_page.dart';
import 'notebook/reminders.dart';
import 'notebook/reminders_page.dart';
import 'search_page.dart';
import 'vault/vault.dart';
import 'vault/vault_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onGoToTab, this.database});

  /// Switches the shell tab (1 accounts, 2 notebook, 3 vault, 4 more).
  final ValueChanged<int> onGoToTab;

  /// Encrypted database; null only in isolated widget tests, where
  /// Home shows the honest empty state instead of sample money.
  final LocketDatabase? database;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  Stream<AccountingSnapshot>? _stream;
  int _streamEpoch = 0;
  String? _email;
  Map<String, TxCategory> _categories = const {};
  bool _addVisible = true;

  /// SMS arrival (MOTION.md #5): ids seen in the previous
  /// snapshot; a new top id after the first load animates in.
  Set<String>? _seenTxIds;
  String? _arrivedTxId;
  final _heroKey = GlobalKey();
  final _recentKey = GlobalKey();
  final _stackKey = GlobalKey();
  AnimationController? _dotController;
  Offset? _dotFrom;
  Offset? _dotTo;
  String? _pulsingTxId;

  @override
  void initState() {
    super.initState();
    AuthService()
        .restoreSession()
        .then((session) {
          if (mounted && session != null) {
            setState(() => _email = session.email);
          }
        })
        .catchError((_) {});
    _loadCategories();
  }

  @override
  void didUpdateWidget(HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.database != widget.database) {
      _stream = null;
      _seenTxIds = null;
      _loadCategories();
    }
  }

  @override
  void dispose() {
    _dotController?.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final db = widget.database;
    if (db == null) return;
    try {
      final rows = await db.select(db.txCategories).get();
      if (mounted) {
        setState(() => _categories = {for (final r in rows) r.id: r});
      }
    } catch (_) {
      // Category captions fall back to «بدون دسته».
    }
  }

  static AccountingSnapshot get _empty {
    final bounds = jalaliMonthBounds(DateTime.now().toUtc());
    return AccountingSnapshot(
      visible: const [],
      hidden: const [],
      totalRial: 0,
      countedAccounts: 0,
      month: MonthSummary(
        monthName: bounds.monthName,
        incomeRial: 0,
        expenseRial: 0,
      ),
      recent: const [],
      pendingSenders: 0,
    );
  }

  void _push(Widget page) =>
      Navigator.of(context).push(SadafPageRoute<void>(builder: (_) => page));

  /// Detect a newly arrived transaction (SMS drain, sync apply)
  /// and run the arrival motion once: row entrance, green dot
  /// arc to the balance, toast with «دیدن» (MOTION.md #5).
  void _noteSnapshot(AccountingSnapshot data) {
    final ids = {for (final r in data.recent) r.transaction.id};
    final seen = _seenTxIds;
    _seenTxIds = ids;
    if (seen == null || data.recent.isEmpty) return;
    final top = data.recent.first;
    if (seen.contains(top.transaction.id)) return;
    _arrivedTxId = top.transaction.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SadafHaptic.success();
      showSadafToast(
        context,
        message: 'تراکنش تازه ثبت شد',
        actionLabel: 'دیدن',
        onAction: () => _openTransaction(top),
      );
      if (sadafReduceMotion(context)) return;
      final stack = _stackKey.currentContext?.findRenderObject() as RenderBox?;
      final hero = _heroKey.currentContext?.findRenderObject() as RenderBox?;
      final recent =
          _recentKey.currentContext?.findRenderObject() as RenderBox?;
      if (stack == null || hero == null || recent == null) return;
      _dotFrom = stack.globalToLocal(
        recent.localToGlobal(Offset(recent.size.width - 40, 30)),
      );
      _dotTo = stack.globalToLocal(
        hero.localToGlobal(Offset(hero.size.width - 60, hero.size.height / 2)),
      );
      _dotController?.dispose();
      _dotController =
          AnimationController(
              vsync: this,
              duration: const Duration(milliseconds: 520),
            )
            ..forward().whenComplete(() {
              if (mounted) {
                setState(() {
                  _dotFrom = null;
                  _dotTo = null;
                });
              }
            });
      setState(() {});
    });
  }

  Future<void> _openTransaction(RecentTransaction item) async {
    final db = widget.database;
    if (db == null) {
      widget.onGoToTab(1);
      return;
    }
    // Row-to-sheet (MOTION.md #6): the row pulses 1→1.03→1 in
    // 180ms while the detail sheet rises.
    if (!sadafReduceMotion(context)) {
      setState(() => _pulsingTxId = item.transaction.id);
      await Future<void>.delayed(SadafEveryday.rowPulse);
      if (!mounted) return;
      setState(() => _pulsingTxId = null);
    }
    await showTransactionDetail(
      context,
      database: db,
      row: TxRow(
        tx: item.transaction,
        account: item.account.account,
        bank: item.account.bank,
        category: _categories[item.transaction.categoryId],
      ),
    );
    _loadCategories();
  }

  Future<void> _quickActions() async {
    final db = widget.database;
    final action = await showSadafSheet<String>(
      context,
      semanticLabel: 'افزودن',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'افزودن',
              style: SadafType.style(
                SadafType.title,
                FontWeight.w800,
                color: SadafColor.ink,
              ),
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafList(
              children: [
                SadafRow(
                  title: 'یادداشت',
                  icon: Icons.note_alt_outlined,
                  showChevron: true,
                  onTap: () => Navigator.of(context).pop('note'),
                ),
                SadafRow(
                  title: 'یادآوری',
                  icon: Icons.schedule_outlined,
                  showChevron: true,
                  onTap: () => Navigator.of(context).pop('reminder'),
                ),
                SadafRow(
                  title: 'رمز جدید',
                  icon: Icons.key_outlined,
                  showChevron: true,
                  onTap: () => Navigator.of(context).pop('password'),
                ),
                SadafRow(
                  title: 'گزارش ماه',
                  icon: Icons.bar_chart_outlined,
                  showChevron: true,
                  onTap: () => Navigator.of(context).pop('report'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'note':
        if (db == null) {
          widget.onGoToTab(2);
          return;
        }
        final service = NotesService(db);
        final entry = await service.create();
        if (mounted) {
          _push(NoteEditorPage(service: service, entry: entry));
        }
      case 'reminder':
        if (db == null) {
          widget.onGoToTab(2);
          return;
        }
        _push(ReminderEditorPage(service: RemindersService(db)));
      case 'password':
        if (db == null) {
          widget.onGoToTab(3);
          return;
        }
        _push(VaultEditorPage(service: VaultService(db)));
      case 'report':
        _push(MonthlyReportPage(database: db));
    }
  }

  List<SadafDeckItem> _deckItems() => [
    // Deck order (SCREENS.md H03): sender, discrepancy, due
    // reminder, link suggestion, due debt/check.
    if (pendingSmsSenders.value > 0)
      SadafDeckItem(
        icon: Icons.mark_email_unread_outlined,
        tone: SadafTone.normal,
        title: 'فرستنده پیامک جدید',
        subtitle: 'برای شروع ردیابی، تأیید شما لازم است',
        actionLabel: 'بررسی',
        onAction: () => _push(SmsSendersPage(database: widget.database)),
      ),
    if (openDiscrepancies.value > 0)
      SadafDeckItem(
        icon: Icons.warning_amber_outlined,
        tone: SadafTone.warn,
        title: 'مغایرت موجودی',
        subtitle:
            '${toPersianDigits('${openDiscrepancies.value}')} مورد نیازمند بررسی شماست',
        actionLabel: 'بازبینی',
        onAction: () => _push(DiscrepancyPage(database: widget.database)),
      ),
    if (dueReminders.value > 0)
      SadafDeckItem(
        icon: Icons.schedule_outlined,
        tone: SadafTone.warn,
        title: 'یادآوری سررسیدشده',
        subtitle:
            '${toPersianDigits('${dueReminders.value}')} یادآوری امروز یا عقب‌افتاده داری',
        actionLabel: 'دیدن',
        onAction: () => _push(RemindersPage(database: widget.database)),
      ),
    if (linkSuggestions.value > 0)
      SadafDeckItem(
        icon: Icons.link_outlined,
        tone: SadafTone.pos,
        title: 'پیشنهاد پیوند تراکنش',
        subtitle:
            '${toPersianDigits('${linkSuggestions.value}')} تراکنش شبیه قسط یا بدهی است؛ تأیید شما لازم است',
        actionLabel: 'بررسی',
        onAction: () => _push(NotificationsPage(database: widget.database)),
      ),
    if (dueObligations.value > 0)
      SadafDeckItem(
        icon: Icons.receipt_long_outlined,
        tone: SadafTone.neg,
        title: 'سررسید بدهی و چک',
        subtitle:
            '${toPersianDigits('${dueObligations.value}')} مورد عقب‌افتاده یا نزدیک سررسید داری',
        actionLabel: 'دیدن',
        onAction: () => _push(ObligationsPage(database: widget.database)),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => Stack(
        key: _stackKey,
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: (n) {
              // Add button hides scrolling down, returns up
              // (COMPONENTS.md).
              if (n is ScrollUpdateNotification &&
                  n.scrollDelta != null &&
                  n.metrics.pixels > 24) {
                final visible = n.scrollDelta! < 0;
                if (visible != _addVisible) {
                  setState(() => _addVisible = visible);
                }
              }
              return false;
            },
            child: RefreshIndicator(
              onRefresh: () async {
                setState(() {
                  _streamEpoch++;
                  _stream = null;
                });
                await _loadCategories();
              },
              child: StreamBuilder<AccountingSnapshot>(
                key: ValueKey(_streamEpoch),
                stream: widget.database == null
                    ? Stream.value(_empty)
                    : _stream ??= AccountsService(widget.database!).watch(),
                builder: (context, snapshot) {
                  final data = snapshot.data;
                  if (data != null) _noteSnapshot(data);
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(16, 16, 16, wide ? 32 : 110),
                    children: [
                      _header(context),
                      const SizedBox(height: SadafSpace.s5),
                      if (snapshot.hasError)
                        SadafErrorState(
                          onRetry: () => setState(() {
                            _streamEpoch++;
                            _stream = null;
                          }),
                        )
                      else if (data == null)
                        const SadafSkeleton(bars: 5, barHeight: 92)
                      else ...[
                        _hero(context, data, hidden),
                        AnimatedBuilder(
                          animation: Listenable.merge([
                            pendingSmsSenders,
                            openDiscrepancies,
                            dueReminders,
                            dueObligations,
                            linkSuggestions,
                          ]),
                          builder: (context, _) {
                            final items = _deckItems();
                            if (items.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Padding(
                              padding: const EdgeInsets.only(
                                top: SadafSpace.s4,
                              ),
                              child: SadafPriorityDeck(items: items),
                            );
                          },
                        ),
                        const SizedBox(height: SadafSpace.s5),
                        _sectionHeader(
                          'خلاصه این ماه',
                          actionLabel: 'گزارش ماه',
                          onAction: () => _push(
                            MonthlyReportPage(database: widget.database),
                          ),
                        ),
                        const SizedBox(height: SadafSpace.s3),
                        SadafFlowTiles(
                          hidden: hidden,
                          tiles: [
                            ('واریز', formatToman(data.month.incomeRial)),
                            ('برداشت', formatToman(data.month.expenseRial)),
                            ('مانده ماه', formatToman(data.month.netRial)),
                          ],
                        ),
                        const SizedBox(height: SadafSpace.s5),
                        _sectionHeader(
                          'تراکنش‌های اخیر',
                          actionLabel: 'همه',
                          onAction: () {
                            final db = widget.database;
                            if (db == null) {
                              widget.onGoToTab(1);
                            } else {
                              _push(TransactionsPage(database: db));
                            }
                          },
                        ),
                        const SizedBox(height: SadafSpace.s3),
                        _recent(context, data, hidden),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
          Positioned(
            left: 20,
            bottom: wide ? 24 : 100,
            child: SadafAddButton(
              label: 'افزودن',
              visible: _addVisible,
              onTap: _quickActions,
            ),
          ),
          if (_dotFrom != null && _dotTo != null && _dotController != null)
            AnimatedBuilder(
              animation: _dotController!,
              builder: (context, _) {
                final t = Curves.easeInOut.transform(_dotController!.value);
                final from = _dotFrom!;
                final to = _dotTo!;
                // Arc: rise above the straight line midway.
                final pos =
                    Offset.lerp(from, to, t)! +
                    Offset(0, -60 * math.sin(math.pi * t));
                return Positioned(
                  left: pos.dx - 6,
                  top: pos.dy - 6,
                  child: Container(
                    width: SadafSize.dot,
                    height: SadafSize.dot,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: SadafColor.pos,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _header(BuildContext context) {
    final now = DateTime.now();
    final jalali = jalaliFromGregorian(now);
    const weekdays = [
      'دوشنبه',
      'سه‌شنبه',
      'چهارشنبه',
      'پنجشنبه',
      'جمعه',
      'شنبه',
      'یکشنبه',
    ];
    final date =
        '${weekdays[now.weekday - 1]} ${toPersianDigits('${jalali.day}')} '
        '${jalali.monthName}';
    final initial = (_email == null || _email!.isEmpty)
        ? 'ل'
        : _email![0].toUpperCase();
    return Row(
      children: [
        SadafAvatar(
          initial: initial,
          onTap: () => _push(AuthPage(database: widget.database)),
        ),
        const SizedBox(width: SadafSpace.s3),
        Expanded(
          child: Semantics(
            button: true,
            label: 'پروفایل',
            child: GestureDetector(
              onTap: () => _push(AuthPage(database: widget.database)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    date,
                    style: SadafType.style(
                      SadafType.cap,
                      FontWeight.w500,
                      color: SadafColor.ink2,
                    ),
                  ),
                  Text(
                    'سلام',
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
          ),
        ),
        SadafIconButton(
          icon: Icons.search,
          label: 'جست‌وجو',
          glass: true,
          onTap: () => _push(SearchPage(database: widget.database)),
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
  }

  Widget _sectionHeader(
    String title, {
    required String actionLabel,
    required VoidCallback onAction,
  }) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: SadafType.style(
            SadafType.title,
            FontWeight.w800,
            color: SadafColor.ink,
          ),
        ),
      ),
      Semantics(
        button: true,
        label: actionLabel,
        child: GestureDetector(
          onTap: onAction,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: SadafSpace.s2,
              vertical: SadafSpace.s1,
            ),
            child: Text(
              actionLabel,
              style: SadafType.style(
                SadafType.sm,
                FontWeight.w600,
                color: SadafColor.accentText,
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _hero(BuildContext context, AccountingSnapshot data, bool hidden) {
    return SadafGlassPanel(
      key: _heroKey,
      alpha: const SadafGlass().heroAlpha + 0.25,
      blur: 30,
      radius: SadafRadius.xl,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'موجودی کل',
                  style: SadafType.style(
                    SadafType.sm,
                    FontWeight.w500,
                    color: SadafColor.ink2,
                  ),
                ),
              ),
              Semantics(
                button: true,
                toggled: hidden,
                label: hidden
                    ? 'موجودی کل، مبالغ پنهان است؛ نمایش مبالغ'
                    : 'موجودی کل؛ پنهان کردن مبالغ',
                child: GestureDetector(
                  onTap: () {
                    SadafHaptic.tick();
                    hideAmountsSetting.value = !hidden;
                  },
                  child: SizedBox(
                    width: SadafSize.tap,
                    height: SadafSize.tap,
                    child: Icon(
                      hidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: SadafSize.icon,
                      color: SadafColor.ink2,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!data.hasAccounts)
            Padding(
              padding: const EdgeInsets.only(top: SadafSpace.s2),
              child: Text(
                'هنوز حسابی تأیید نشده است',
                style: SadafType.style(
                  SadafType.body,
                  FontWeight.w500,
                  color: SadafColor.ink2,
                ),
              ),
            )
          else ...[
            _HeroFigure(figure: formatToman(data.totalRial), hidden: hidden),
            Text(
              'مجموع ${toPersianDigits('${data.countedAccounts}')} حساب بانکی',
              style: SadafType.style(
                SadafType.sm,
                FontWeight.w400,
                color: SadafColor.ink2,
              ),
            ),
            if (!hidden && data.balanceTrendRial.length >= 2) ...[
              const SizedBox(height: SadafSpace.s2),
              SizedBox(
                height: 44,
                child: CustomPaint(
                  painter: _SparklinePainter(data.balanceTrendRial),
                  size: Size.infinite,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _recent(BuildContext context, AccountingSnapshot data, bool hidden) {
    if (data.recent.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: SadafColor.surface,
          borderRadius: BorderRadius.circular(SadafRadius.lg),
          border: Border.all(color: SadafColor.edge),
        ),
        child: SadafEmptyState(
          icon: Icons.account_balance_wallet_outlined,
          message:
              'وقتی پیامک بانکی برسد و فرستنده‌اش را تأیید کنید، '
              'تراکنش‌ها خودکار اینجا می‌آیند.',
          actionLabel: 'دیدن حساب‌ها و فرستنده‌ها',
          onAction: () => widget.onGoToTab(1),
        ),
      );
    }
    return SadafList(
      key: _recentKey,
      children: [
        for (final item in data.recent.take(4))
          _recentRow(context, item, hidden),
      ],
    );
  }

  Widget _recentRow(BuildContext context, RecentTransaction item, bool hidden) {
    final tx = item.transaction;
    final at = tx.inTextAt ?? tx.occurredAt;
    final tehran = at.toUtc().add(const Duration(hours: 3, minutes: 30));
    final time =
        '${toPersianDigits(tehran.hour.toString().padLeft(2, '0'))}:'
        '${toPersianDigits(tehran.minute.toString().padLeft(2, '0'))}';
    final category = _categories[tx.categoryId]?.name ?? 'بدون دسته';
    final caption =
        '${item.account.bank.name} · ${jalaliDayLabel(at)}، $time · $category';
    final arrived = tx.id == _arrivedTxId;
    final row = SadafRow(
      title: item.title,
      caption: caption,
      icon: item.isCredit ? Icons.arrow_downward : Icons.arrow_upward,
      tone: item.isCredit ? SadafTone.pos : SadafTone.normal,
      trailing: Text(
        hidden
            ? '••••••'
            : formatToman(item.signedRial, showPlus: item.isCredit),
        style: SadafType.style(
          SadafType.body,
          FontWeight.w700,
          color: item.isCredit ? SadafColor.pos : SadafColor.ink,
        ),
      ),
      onTap: () => _openTransaction(item),
    );
    final pulsed = AnimatedScale(
      scale: _pulsingTxId == tx.id ? 1.03 : 1,
      duration: sadafDuration(context, SadafEveryday.rowPulse),
      child: row,
    );
    if (!arrived || sadafReduceMotion(context)) return pulsed;
    // SMS arrival row entrance: -24px, scale .97, fade, 380ms
    // cubic(.3,1.5,.5,1) (MOTION.md #5).
    return TweenAnimationBuilder<double>(
      key: ValueKey('arrived-${tx.id}'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: SadafMotionToken.easePop,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, -24 * (1 - t)),
          child: Transform.scale(scale: 0.97 + 0.03 * t, child: child),
        ),
      ),
      child: pulsed,
    );
  }
}

/// Hero figure with digit roll and the frost-wipe hide: an
/// opaque dots pane clips in from the left (frost spring);
/// at rest hidden amounts are dots, never blur (owner rule).
class _HeroFigure extends StatefulWidget {
  const _HeroFigure({required this.figure, required this.hidden});
  final String figure;
  final bool hidden;

  @override
  State<_HeroFigure> createState() => _HeroFigureState();
}

class _HeroFigureState extends State<_HeroFigure>
    with SingleTickerProviderStateMixin {
  late final SadafSpringValue _frost = SadafSpringValue(
    vsync: this,
    initial: widget.hidden ? 1 : 0,
    spring: SadafSpring.frost,
  );

  @override
  void didUpdateWidget(_HeroFigure oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.hidden != widget.hidden) {
      _frost.animateTo(widget.hidden ? 1 : 0);
    }
  }

  @override
  void dispose() {
    _frost.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _frost.reduceMotion = sadafReduceMotion(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: AnimatedBuilder(
              animation: _frost,
              builder: (context, _) {
                final t = _frost.value.clamp(0.0, 1.0);
                return Stack(
                  children: [
                    // Under the frost pane the real figure stays
                    // out of semantics while hidden.
                    ExcludeSemantics(
                      excluding: widget.hidden,
                      child: Opacity(
                        opacity: (1 - t).clamp(0.0, 1.0),
                        child: SadafDigitRoll(figure: widget.figure),
                      ),
                    ),
                    if (t > 0)
                      Positioned.fill(
                        child: ClipRect(
                          clipper: _FrostClipper(t),
                          child: Container(
                            alignment: AlignmentDirectional.centerStart,
                            padding: const EdgeInsets.symmetric(
                              horizontal: SadafSpace.s4,
                            ),
                            decoration: BoxDecoration(
                              color: SadafColor.surface.withValues(alpha: 1),
                              borderRadius: BorderRadius.circular(
                                SadafRadius.md,
                              ),
                              border: Border.all(color: SadafColor.edge),
                            ),
                            child: Semantics(
                              label: 'مبلغ پنهان است',
                              child: Text(
                                '••••••••',
                                style: SadafType.style(
                                  SadafType.num,
                                  FontWeight.w800,
                                  color: SadafColor.ink2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        const SizedBox(width: SadafSpace.s2),
        Text(
          'تومان',
          style: SadafType.style(
            SadafType.body,
            FontWeight.w500,
            color: SadafColor.ink2,
          ),
        ),
      ],
    );
  }
}

/// Frost wipe: clip inset from the left edge (MOTION.md #4).
class _FrostClipper extends CustomClipper<Rect> {
  const _FrostClipper(this.t);
  final double t;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(size.width * (1 - t), 0, size.width, size.height);

  @override
  bool shouldReclip(_FrostClipper oldClipper) => oldClipper.t != t;
}

/// 30-day balance sparkline from real daily totals.
class _SparklinePainter extends CustomPainter {
  const _SparklinePainter(this.points);
  final List<int> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final minV = points.reduce(math.min).toDouble();
    final maxV = points.reduce(math.max).toDouble();
    final span = (maxV - minV).abs() < 1 ? 1.0 : maxV - minV;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      // Oldest at the right (RTL reading), newest at the left.
      final x = size.width - size.width * i / (points.length - 1);
      final y = size.height - 4 - (size.height - 8) * (points[i] - minV) / span;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = SadafColor.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter oldDelegate) =>
      oldDelegate.points != points;
}
