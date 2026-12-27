/// Global search (H05), Sadaf Phase 2 Stage 4 (R-092).
///
/// Results grouped as in the prototype: transactions, notes,
/// vault — plus reminders and debts/checks groups so nothing
/// that was findable before stops being findable. Queries are
/// the existing services only (100-transaction limit unchanged,
/// audit A07); vault rows show the title only, never the secret.
/// No sample rows: with no database the page shows its honest
/// empty hint.
library;

import 'package:material_ui/material_ui.dart';

import '../core/db/database.dart';
import '../core/money.dart';
import '../core/settings.dart';
import '../design/components.dart';
import '../design/motion.dart';
import '../design/states.dart';
import '../design/tokens.dart';
import 'accounting/transactions.dart';
import 'accounting/transactions_page.dart';
import 'notebook/notes.dart';
import 'notebook/notebook_page.dart';
import 'notebook/obligations.dart';
import 'notebook/obligations_page.dart';
import 'notebook/reminders.dart';
import 'notebook/reminders_page.dart';
import 'vault/vault.dart';
import 'vault/vault_page.dart';

class _Hit {
  const _Hit({
    required this.icon,
    required this.tone,
    required this.title,
    required this.caption,
    required this.haystack,
    required this.onTap,
    this.trailing,
  });
  final IconData icon;
  final SadafTone tone;
  final String title;
  final String caption;
  final String haystack;
  final VoidCallback onTap;
  final Widget? trailing;
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.database});
  final LocketDatabase? database;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String _query = '';
  bool _loaded = false;
  bool _failed = false;
  List<NoteEntry> _notes = const [];
  List<ReminderEntry> _reminders = const [];
  List<ObligationEntry> _obligations = const [];
  List<TxRow> _transactions = const [];
  List<VaultEntry> _vault = const [];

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
    // Archived notes stay findable; trash does not.
    final noteLists = await Future.wait([
      NotesService(db).list(),
      NotesService(db).list(filter: NoteFilter.archived),
    ]);
    final obligations = await ObligationsService(db).list();
    final reminderGroups = await RemindersService(db).grouped();
    // Obligation auto due-date reminders duplicate their
    // obligation row in search; list the obligation only.
    final autoIds = {
      for (final item in obligations) item.obligation.reminderId,
    };
    final transactions = await TransactionsService(db)
        .page(const TxFilter(), limit: 100, suggest: false);
    final vault = await VaultService(db).list();
    if (!mounted) return;
    setState(() {
      _notes = [...noteLists[0], ...noteLists[1]];
      _obligations = obligations;
      _reminders = [
        for (final group in ReminderGroup.values)
          ...?reminderGroups[group]?.where(
            (e) => !autoIds.contains(e.reminder.id),
          ),
      ];
      _transactions = transactions;
      _vault = vault;
      _loaded = true;
      _failed = false;
    });
  }

  void _push(Widget page) =>
      Navigator.of(context).push(SadafPageRoute<void>(builder: (_) => page));

  String _timeLabel(DateTime utc) {
    final tehran = utc.toUtc().add(const Duration(hours: 3, minutes: 30));
    return '${toPersianDigits(tehran.hour.toString().padLeft(2, '0'))}:'
        '${toPersianDigits(tehran.minute.toString().padLeft(2, '0'))}';
  }

  List<(String, List<_Hit>)> _groups() {
    final db = widget.database;
    final hidden = hideAmountsSetting.value;
    return [
      (
        'تراکنش‌ها',
        [
          for (final row in _transactions)
            _Hit(
              icon: row.isCredit ? Icons.arrow_downward : Icons.arrow_upward,
              tone: row.isCredit ? SadafTone.pos : SadafTone.normal,
              title: row.title,
              caption:
                  '${row.bank.name} · ${jalaliDayLabel(row.effectiveAt)}، '
                  '${_timeLabel(row.effectiveAt)} · '
                  '${row.category?.name ?? 'بدون دسته'}',
              haystack:
                  '${row.title} ${row.bank.name} ${row.tx.merchant ?? ''} '
                  '${row.tx.reason ?? ''} ${row.tx.description ?? ''}',
              trailing: Text(
                hidden
                    ? '••••••'
                    : formatToman(row.signedRial, showPlus: row.isCredit),
                style: SadafType.style(
                  SadafType.body,
                  FontWeight.w700,
                  color: row.isCredit ? SadafColor.pos : SadafColor.ink,
                ),
              ),
              onTap: () {
                if (db != null) {
                  showTransactionDetail(context, database: db, row: row);
                }
              },
            ),
        ],
      ),
      (
        'یادداشت‌ها',
        [
          for (final entry in _notes)
            _Hit(
              icon: entry.isChecklist
                  ? Icons.check_box_outlined
                  : Icons.note_alt_outlined,
              tone: SadafTone.normal,
              title: entry.displayTitle,
              caption: entry.isChecklist
                  ? '${entry.preview} · ${noteUpdatedLabel(entry.note.updatedAt)}'
                  : '${entry.note.archived ? 'بایگانی · ' : ''}'
                        '${noteUpdatedLabel(entry.note.updatedAt)}',
              haystack:
                  '${entry.note.title} ${entry.note.body} '
                  '${entry.items.map((i) => i.itemText).join(' ')}',
              trailing: entry.note.pinned
                  ? const Icon(
                      Icons.push_pin_outlined,
                      size: 18,
                      color: SadafColor.ink2,
                    )
                  : null,
              onTap: () {
                if (db != null) {
                  _push(
                    NoteEditorPage(service: NotesService(db), entry: entry),
                  );
                }
              },
            ),
        ],
      ),
      (
        'یادآوری‌ها',
        [
          for (final entry in _reminders)
            _Hit(
              icon: reminderKindIcon(entry.kind),
              tone: SadafTone.warn,
              title: entry.reminder.title,
              caption: hidden ? entry.subtitleWithoutAmount : entry.subtitle,
              haystack:
                  '${entry.reminder.title} '
                  '${entry.reminder.personName ?? ''} '
                  '${entry.reminder.note ?? ''} ${entry.kind.label}',
              onTap: () => _push(RemindersPage(database: db)),
            ),
        ],
      ),
      (
        'بدهی و چک',
        [
          for (final entry in _obligations)
            _Hit(
              icon: obligationKindIcon(entry.kind),
              tone: SadafTone.neg,
              title: entry.obligation.title,
              caption: hidden ? entry.subtitleWithoutAmount : entry.subtitle,
              haystack:
                  '${entry.obligation.title} '
                  '${entry.obligation.personName ?? ''} '
                  '${entry.obligation.note ?? ''} ${entry.kindLabel}',
              onTap: () {
                if (db != null) {
                  _push(
                    ObligationDetailPage(
                      service: ObligationsService(db),
                      obligationId: entry.obligation.id,
                    ),
                  );
                }
              },
            ),
        ],
      ),
      (
        'گاوصندوق',
        [
          for (final entry in _vault)
            _Hit(
              icon: vaultKindIcon(entry.kind),
              tone: SadafTone.normal,
              title: entry.item.title,
              caption: entry.kind.label,
              haystack:
                  '${entry.item.title} ${entry.item.username ?? ''} '
                  '${entry.item.totpIssuer ?? ''} ${entry.kind.label}',
              onTap: () {
                if (db != null) {
                  _push(
                    VaultDetailPage(
                      service: VaultService(db),
                      itemId: entry.item.id,
                    ),
                  );
                }
              },
            ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final query = normalizeNoteSearch(_query);
    final words = query.isEmpty
        ? const <String>[]
        : query.split(RegExp(r'\s+'));
    final groups = [
      for (final (title, hits) in _groups())
        (
          title,
          hits
              .where(
                (h) => words.every(
                  normalizeNoteSearch('${h.title} ${h.caption} ${h.haystack}')
                      .contains,
                ),
              )
              .toList(),
        ),
    ].where((g) => g.$2.isNotEmpty).toList();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                SadafHeader(
                  title: 'جست‌وجوی سراسری',
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(height: SadafSpace.s3),
                TextField(
                  autofocus: true,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  style: SadafType.style(
                    SadafType.body,
                    FontWeight.w500,
                    color: SadafColor.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: 'جست‌وجو',
                    hintStyle: SadafType.style(
                      SadafType.body,
                      FontWeight.w400,
                      color: SadafColor.ink2,
                    ),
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
                      borderSide: const BorderSide(
                        color: SadafColor.accent,
                        width: 2,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: SadafSpace.s4),
                if (!_loaded)
                  const SadafSkeleton(bars: 4)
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
                else if (query.isEmpty)
                  const SadafEmptyState(
                    icon: Icons.search,
                    message:
                        'عبارت را بنویس تا در تراکنش‌ها، یادداشت‌ها و '
                        'گاوصندوق جست‌وجو شود.',
                  )
                else if (groups.isEmpty)
                  const SadafEmptyState(
                    icon: Icons.search_off_outlined,
                    message: 'چیزی با این جست‌وجو پیدا نشد.',
                  )
                else
                  for (final (title, hits) in groups) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        top: SadafSpace.s4,
                        bottom: SadafSpace.s3,
                      ),
                      child: Text(
                        title,
                        style: SadafType.style(
                          SadafType.title,
                          FontWeight.w800,
                          color: SadafColor.ink,
                        ),
                      ),
                    ),
                    SadafList(
                      children: [
                        for (final hit in hits)
                          SadafRow(
                            title: hit.title,
                            caption: hit.caption,
                            icon: hit.icon,
                            tone: hit.tone,
                            trailing: hit.trailing,
                            onTap: hit.onTap,
                          ),
                      ],
                    ),
                  ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
