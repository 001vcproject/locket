/// Notebook tab (N01-N05), Sadaf Phase 2 Stage 6 (R-092).
///
/// Segments یادداشت‌ها / یادآوری‌ها / بدهی و چک; the add button
/// follows the segment. Notes and checklists are real rows from
/// the encrypted database: pin, archive, search, filters, trash
/// with restore and delete-forever, debounced autosave in the
/// editor, checklist grip reorder. Menus and confirms are Sadaf
/// sheets, never dialogs. Logic lives in notes.dart /
/// reminders.dart / obligations.dart and is untouched.
///
/// Integration (Stage 6B, obligations worker): segment 3 embeds
/// `ObligationsPage(database: ..., embedded: true)` — the
/// embedded flag is assumed to land with that worker, mirroring
/// [RemindersPage.embedded]. The debts add button defaults to
/// pushing the public [ObligationEditorPage] and remounting the
/// embedded list on save; [NotebookPage.onAddObligation] lets
/// the integrator override that wiring.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import '../search_page.dart';
import 'notes.dart';
import 'obligations.dart';
import 'obligations_page.dart';
import 'reminders.dart';
import 'reminders_page.dart';

/// Pending-autosave flush registry (audit R-096 L-15): the note
/// editor registers its flush here; the shell starts it before
/// navigating to the PIN page and awaits it before closing the
/// database, so an auto-lock inside the 400ms debounce window
/// cannot lose the last edit. The lock UI still appears at once.
abstract final class NoteFlushRegistry {
  static final _flushers = <Future<void> Function()>{};

  static void register(Future<void> Function() flusher) =>
      _flushers.add(flusher);

  static void unregister(Future<void> Function() flusher) =>
      _flushers.remove(flusher);

  static Future<void> flushAll() async {
    for (final flusher in List.of(_flushers)) {
      try {
        await flusher();
      } catch (_) {
        // Database already closing; nothing safe left to do.
      }
    }
  }
}

class NotebookPage extends StatefulWidget {
  const NotebookPage({
    super.key,
    this.database,
    this.active = true,
    this.initialSegment = 0,
    this.onAddObligation,
  });

  final LocketDatabase? database;

  /// True while this is the visible tab (step 10.2 reload guard).
  final bool active;

  /// 0 notes, 1 reminders, 2 debts and checks.
  final int initialSegment;

  /// Integration point for the debts segment add button. When
  /// null, the button pushes [ObligationEditorPage] directly
  /// and remounts the embedded obligations list after a save.
  final VoidCallback? onAddObligation;

  @override
  State<NotebookPage> createState() => _NotebookPageState();
}

class _NotebookPageState extends State<NotebookPage> {
  late int _segment = widget.initialSegment.clamp(0, 2);
  NoteFilter _filter = NoteFilter.all;
  String _query = '';
  final _searchController = TextEditingController();
  List<NoteEntry> _entries = const [];
  bool _loading = true;
  bool _failed = false;
  Timer? _searchDebounce;
  int _reloadGeneration = 0;

  /// Bumped after creating a reminder/obligation from the
  /// segment add button so the embedded list remounts and
  /// reloads (the editor is pushed from here, above the list).
  final _addButtonKey = GlobalKey();
  int _remindersEpoch = 0;
  int _obligationsEpoch = 0;

  NotesService? get _service =>
      widget.database == null ? null : NotesService(widget.database!);

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(NotebookPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Phase-9 audit: notes created from Home/Ctrl+N must appear
    // when the tab is shown again; state (query/filter) is kept.
    // Step 10.2: only on becoming visible / database change, not
    // on every shell rebuild.
    if (oldWidget.database != widget.database ||
        (!oldWidget.active && widget.active)) {
      _reload();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final generation = ++_reloadGeneration;
    try {
      final entries = await service.list(filter: _filter, query: _query);
      if (!mounted || generation != _reloadGeneration) return;
      setState(() {
        _entries = entries;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      // Audit R-096 L-30: error state with retry, not an
      // endless skeleton. No error detail (may carry data).
      if (!mounted || generation != _reloadGeneration) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _open(NoteEntry? entry, {NoteKind kind = NoteKind.text}) async {
    final service = _service;
    if (service == null) return;
    final target = entry ?? await service.create(kind: kind);
    if (!mounted) return;
    await Navigator.of(context).push(
      entry == null
          ? SadafAddMorphRoute<void>(
              sourceRect: sadafRectOf(_addButtonKey.currentContext),
              builder: (_) => NoteEditorPage(service: service, entry: target),
            )
          : SadafPageRoute<void>(
              builder: (_) => NoteEditorPage(service: service, entry: target),
            ),
    );
    await _reload();
  }

  Future<void> _act(Future<void> Function(NotesService s) action) async {
    final service = _service;
    if (service == null) return;
    await action(service);
    await _reload();
  }

  void _toast(String message) => showSadafToast(context, message: message);

  Future<void> _confirmDeleteForever(NoteEntry entry) async {
    final ok = await showDeleteNoteForeverSheet(
      context,
      title: entry.displayTitle,
    );
    if (ok == true) {
      await _act((s) => s.deleteForever(entry.note.id));
      if (mounted) _toast('یادداشت برای همیشه حذف شد');
    }
  }

  static const _filters = <(NoteFilter, String)>[
    (NoteFilter.all, 'همه'),
    (NoteFilter.pinned, 'سنجاق‌شده'),
    (NoteFilter.checklists, 'چک‌لیست‌ها'),
    (NoteFilter.archived, 'بایگانی'),
    (NoteFilter.trash, 'سطل'),
  ];

  String get _emptyMessage => switch (_filter) {
    NoteFilter.all =>
      _query.isEmpty
          ? 'هنوز یادداشتی نداری. با دکمه زیر اولین یادداشت را بساز.'
          : 'یادداشتی با این جست‌وجو پیدا نشد.',
    NoteFilter.pinned => 'یادداشت سنجاق‌شده‌ای نیست.',
    NoteFilter.checklists => 'چک‌لیستی نیست.',
    NoteFilter.archived => 'بایگانی خالی است.',
    NoteFilter.trash => 'سطل خالی است.',
  };

  /// N02 kind picker sheet, opened by the add-morph button.
  Future<void> _addNote() async {
    final kind = await showSadafSheet<NoteKind>(
      context,
      semanticLabel: 'افزودن',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Builder(
          builder: (sheetContext) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'افزودن',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s3),
              SadafList(
                children: [
                  SadafRow(
                    title: 'یادداشت جدید',
                    icon: Icons.note_alt_outlined,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop(NoteKind.text),
                  ),
                  SadafRow(
                    title: 'چک‌لیست جدید',
                    icon: Icons.checklist_outlined,
                    showChevron: true,
                    onTap: () =>
                        Navigator.of(sheetContext).pop(NoteKind.checklist),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (kind != null) await _open(null, kind: kind);
  }

  Future<void> _addReminder() async {
    final db = widget.database;
    if (db == null) return;
    final saved = await Navigator.of(context).push<bool>(
      SadafAddMorphRoute<bool>(
        sourceRect: sadafRectOf(_addButtonKey.currentContext),
        builder: (_) => ReminderEditorPage(service: RemindersService(db)),
      ),
    );
    if (saved == true && mounted) {
      setState(() => _remindersEpoch++);
    }
  }

  Future<void> _addObligation() async {
    final override = widget.onAddObligation;
    if (override != null) {
      override();
      return;
    }
    final db = widget.database;
    if (db == null) return;
    final saved = await Navigator.of(context).push<bool>(
      SadafAddMorphRoute<bool>(
        sourceRect: sadafRectOf(_addButtonKey.currentContext),
        builder: (_) => ObligationEditorPage(service: ObligationsService(db)),
      ),
    );
    if (saved == true && mounted) {
      setState(() => _obligationsEpoch++);
    }
  }

  (String, Future<void> Function()?) get _addAction => switch (_segment) {
    1 => ('یادآوری جدید', widget.database == null ? null : _addReminder),
    2 => ('مورد جدید', widget.database == null ? null : _addObligation),
    _ => ('یادداشت جدید', _service == null ? null : _addNote),
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final (addLabel, addAction) = _addAction;
    return Stack(
      children: [
        ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 16, 16, wide ? 32 : 110),
          children: [
            _header(),
            const SizedBox(height: SadafSpace.s4),
            SadafSegmented(
              labels: const ['یادداشت‌ها', 'یادآوری‌ها', 'بدهی و چک'],
              selectedIndex: _segment,
              onSelected: (i) {
                SadafHaptic.tick();
                setState(() => _segment = i);
              },
            ),
            const SizedBox(height: SadafSpace.s4),
            ...switch (_segment) {
              1 => [
                RemindersPage(
                  key: ValueKey('reminders-$_remindersEpoch'),
                  database: widget.database,
                  embedded: true,
                ),
              ],
              2 => [
                // INTEGRATION (Stage 6B): embedded obligations
                // content, mirroring RemindersPage.embedded.
                ObligationsPage(
                  key: ValueKey('obligations-$_obligationsEpoch'),
                  database: widget.database,
                  embedded: true,
                ),
              ],
              _ => _notesBody(),
            },
          ],
        ),
        Positioned(
          left: 20,
          bottom: wide ? 24 : 100,
          child: MorphAddButton(
            key: _addButtonKey,
            label: addLabel,
            onTap: addAction,
          ),
        ),
      ],
    );
  }

  Widget _header() => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text('دفترچه', style: sadafText(SadafType.h, FontWeight.w800)),
        ),
      ),
      SadafIconButton(
        icon: Icons.search,
        label: 'جست‌وجو',
        glass: true,
        onTap: () => Navigator.of(context).push(
          SadafPageRoute<void>(
            builder: (_) => SearchPage(database: widget.database),
          ),
        ),
      ),
    ],
  );

  List<Widget> _notesBody() => [
    TextField(
      controller: _searchController,
      style: sadafText(SadafType.body, FontWeight.w500),
      decoration: InputDecoration(
        hintText: 'جست‌وجو در یادداشت‌ها',
        hintStyle: sadafText(SadafType.body, FontWeight.w400, SadafColor.ink2),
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
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'پاک کردن جست‌وجو',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () {
                  _searchController.clear();
                  setState(() => _query = '');
                  _reload();
                },
              ),
      ),
      onChanged: (v) {
        setState(() => _query = v.trim());
        _searchDebounce?.cancel();
        _searchDebounce = Timer(const Duration(milliseconds: 250), _reload);
      },
    ),
    const SizedBox(height: SadafSpace.s3),
    SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (filter, label) in _filters) ...[
            SadafChip(
              label: label,
              selected: _filter == filter,
              onTap: () {
                setState(() => _filter = filter);
                _reload();
              },
            ),
            const SizedBox(width: SadafSpace.s2),
          ],
        ],
      ),
    ),
    const SizedBox(height: SadafSpace.s4),
    if (_loading)
      const SadafSkeleton(bars: 3)
    else if (_failed)
      SadafErrorState(onRetry: _reload)
    else if (_entries.isEmpty)
      SadafEmptyState(
        icon: _filter == NoteFilter.trash
            ? Icons.delete_outline
            : Icons.note_alt_outlined,
        message: _emptyMessage,
      )
    else
      SadafList(children: [for (final entry in _entries) _noteRow(entry)]),
  ];

  Future<void> _noteMenu(NoteEntry entry) async {
    final note = entry.note;
    final action = await showNoteMenuSheet(
      context,
      pinned: note.pinned,
      archived: note.archived,
      trashed: entry.trashed,
      includePin: true,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'pin':
        await _act((s) => s.setPinned(note.id, !note.pinned));
      case 'archive':
        await _act((s) => s.setArchived(note.id, !note.archived));
        if (mounted) {
          _toast(note.archived ? 'از بایگانی برگشت' : 'بایگانی شد');
        }
      case 'trash':
        await _act((s) => s.trash(note.id));
        if (mounted) _toast('به سطل رفت');
      case 'restore':
        await _act((s) => s.restore(note.id));
        if (mounted) _toast('یادداشت برگشت');
      case 'delete':
        await _confirmDeleteForever(entry);
    }
  }

  Widget _noteRow(NoteEntry entry) {
    final note = entry.note;
    final row = _NoteRowContent(
      entry: entry,
      onTap: () => _open(entry),
      onMenu: () => _noteMenu(entry),
    );
    // Swipe shortcuts (menu stays the accessible path): right
    // pins / restores, left archives / deletes forever.
    return SadafSwipeRow(
      doneLabel: entry.trashed
          ? 'بازگردانی'
          : note.pinned
          ? 'برداشتن سنجاق'
          : 'سنجاق',
      snoozeLabel: entry.trashed
          ? 'حذف همیشگی'
          : note.archived
          ? 'برگرداندن'
          : 'بایگانی',
      onDone: () async {
        if (entry.trashed) {
          await _act((s) => s.restore(note.id));
          if (mounted) _toast('یادداشت برگشت');
        } else {
          await _act((s) => s.setPinned(note.id, !note.pinned));
        }
      },
      onSnooze: () async {
        if (entry.trashed) {
          await _confirmDeleteForever(entry);
        } else {
          await _act((s) => s.setArchived(note.id, !note.archived));
          if (mounted) {
            _toast(note.archived ? 'از بایگانی برگشت' : 'بایگانی شد');
          }
        }
      },
      child: row,
    );
  }
}

class _NoteRowContent extends StatelessWidget {
  const _NoteRowContent({
    required this.entry,
    required this.onTap,
    required this.onMenu,
  });

  final NoteEntry entry;
  final VoidCallback onTap;
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context) {
    final note = entry.note;
    final updated = noteUpdatedLabel(note.updatedAt);
    return Semantics(
      button: true,
      label: entry.displayTitle,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: SadafSize.row),
          padding: const EdgeInsets.symmetric(
            horizontal: SadafSpace.s4,
            vertical: SadafSpace.s2,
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
                  entry.isChecklist
                      ? Icons.checklist_outlined
                      : Icons.note_alt_outlined,
                  size: SadafSize.icon,
                  color: SadafColor.accentText,
                ),
              ),
              const SizedBox(width: SadafSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      entry.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sadafText(SadafType.body, FontWeight.w700),
                    ),
                    Row(
                      children: [
                        if (entry.preview.isNotEmpty) ...[
                          Flexible(
                            child: Text(
                              entry.preview,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: sadafText(
                                SadafType.cap,
                                FontWeight.w400,
                                SadafColor.ink2,
                              ),
                            ),
                          ),
                          Text(
                            ' · ',
                            style: sadafText(
                              SadafType.cap,
                              FontWeight.w400,
                              SadafColor.ink2,
                            ),
                          ),
                        ],
                        Flexible(
                          child: Text(
                            updated,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: sadafText(
                              SadafType.cap,
                              FontWeight.w400,
                              SadafColor.ink2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (note.pinned && !entry.trashed)
                const Padding(
                  padding: EdgeInsetsDirectional.only(start: SadafSpace.s2),
                  child: Icon(
                    Icons.push_pin,
                    size: 16,
                    color: SadafColor.accentText,
                  ),
                ),
              SadafIconButton(
                icon: Icons.more_vert,
                label: 'گزینه‌های ${entry.displayTitle}',
                onTap: onMenu,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// N04 note menu sheet. Returns 'pin' | 'archive' | 'trash' |
/// 'restore' | 'delete', or null when dismissed. The editor
/// hides the pin row (pin lives in its header, per prototype).
Future<String?> showNoteMenuSheet(
  BuildContext context, {
  required bool pinned,
  required bool archived,
  required bool trashed,
  bool includePin = false,
}) => showSadafSheet<String>(
  context,
  semanticLabel: 'گزینه‌ها',
  child: Padding(
    padding: const EdgeInsets.fromLTRB(
      SadafSpace.s4,
      0,
      SadafSpace.s4,
      SadafSpace.s5,
    ),
    child: Builder(
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('گزینه‌ها', style: sadafText(SadafType.title, FontWeight.w800)),
          const SizedBox(height: SadafSpace.s3),
          SadafList(
            children: [
              if (trashed) ...[
                SadafRow(
                  title: 'بازگردانی',
                  icon: Icons.undo_outlined,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('restore'),
                ),
                SadafRow(
                  title: 'حذف همیشگی',
                  icon: Icons.delete_outline,
                  tone: SadafTone.neg,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('delete'),
                ),
              ] else ...[
                if (includePin)
                  SadafRow(
                    title: pinned ? 'برداشتن سنجاق' : 'سنجاق کردن',
                    icon: pinned ? Icons.push_pin : Icons.push_pin_outlined,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop('pin'),
                  ),
                SadafRow(
                  title: archived ? 'برگرداندن از بایگانی' : 'بایگانی',
                  icon: archived
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('archive'),
                ),
                SadafRow(
                  title: 'انتقال به سطل',
                  icon: Icons.delete_outline,
                  tone: SadafTone.neg,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('trash'),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  ),
);

/// N05 delete-forever confirm sheet (never a dialog).
Future<bool?> showDeleteNoteForeverSheet(
  BuildContext context, {
  required String title,
}) => showSadafSheet<bool>(
  context,
  semanticLabel: 'حذف همیشگی؟',
  child: Padding(
    padding: const EdgeInsets.fromLTRB(
      SadafSpace.s4,
      0,
      SadafSpace.s4,
      SadafSpace.s5,
    ),
    child: Builder(
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'حذف همیشگی؟',
            style: sadafText(SadafType.title, FontWeight.w800),
          ),
          const SizedBox(height: SadafSpace.s2),
          Text(
            '«$title» برای همیشه حذف می‌شود و برگشتی ندارد.',
            style: sadafText(SadafType.body, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: 'حذف همیشگی',
            kind: SadafButtonKind.danger,
            onTap: () => Navigator.of(sheetContext).pop(true),
          ),
          const SizedBox(height: SadafSpace.s2),
          SadafButton(
            label: 'انصراف',
            kind: SadafButtonKind.text,
            onTap: () => Navigator.of(sheetContext).pop(false),
          ),
        ],
      ),
    ),
  ),
);

/// Note editor (N03): title + body (text note) or checklist
/// rows with grip reorder, debounced autosave, explicit ذخیره.
/// An empty note left behind is discarded. Trashed notes open
/// read-only with restore / delete-forever.
class NoteEditorPage extends StatefulWidget {
  const NoteEditorPage({super.key, required this.service, required this.entry});

  final NotesService service;
  final NoteEntry entry;

  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  late bool _pinned;
  late bool _archived;
  late bool _trashed;
  List<NoteChecklistItem> _items = const [];
  final _itemControllers = <String, TextEditingController>{};
  final _itemFocus = <String, FocusNode>{};
  Timer? _saveTimer;
  bool _dirtyText = false;
  bool _leaving = false;
  final _pendingItemWrites = <Future<void>>{};

  Note get _note => widget.entry.note;
  bool get _isChecklist => widget.entry.isChecklist;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: _note.title);
    _body = TextEditingController(text: _note.body);
    _pinned = _note.pinned;
    _archived = _note.archived;
    _trashed = widget.entry.trashed;
    _items = List.of(widget.entry.items);
    for (final item in _items) {
      _controllerFor(item);
    }
    NoteFlushRegistry.register(_flushForLock);
  }

  /// Lock-time flush (R-096 L-15): capture text synchronously
  /// (the editor may dispose while the write runs), cancel the
  /// debounce, write now, and await checklist item writes.
  Future<void> _flushForLock() async {
    _saveTimer?.cancel();
    final title = _title.text;
    final body = _body.text;
    final dirty = _dirtyText && !_trashed;
    _dirtyText = false;
    if (dirty) {
      await widget.service.updateText(_note.id, title: title, body: body);
    }
    if (_pendingItemWrites.isNotEmpty) {
      await Future.wait(List.of(_pendingItemWrites));
    }
  }

  TextEditingController _controllerFor(NoteChecklistItem item) =>
      _itemControllers.putIfAbsent(
        item.id,
        () => TextEditingController(text: item.itemText),
      );

  FocusNode _focusFor(String itemId) =>
      _itemFocus.putIfAbsent(itemId, FocusNode.new);

  @override
  void dispose() {
    NoteFlushRegistry.unregister(_flushForLock);
    _saveTimer?.cancel();
    _title.dispose();
    _body.dispose();
    for (final c in _itemControllers.values) {
      c.dispose();
    }
    for (final f in _itemFocus.values) {
      f.dispose();
    }
    super.dispose();
  }

  /// Flush pending autosave, then drop a still-empty note so
  /// backing out of a fresh note leaves no trace. Runs before
  /// the pop completes (PopScope), so the list never reloads
  /// ahead of the discard.
  Future<void> _flushAndDiscard() async {
    _saveTimer?.cancel();
    if (_dirtyText && !_trashed) {
      _dirtyText = false;
      await widget.service.updateText(
        _note.id,
        title: _title.text,
        body: _body.text,
      );
    }
    if (!_trashed) await widget.service.discardIfEmpty(_note.id);
  }

  Future<void> _saveAndLeave() async {
    if (_leaving) return;
    _leaving = true;
    await _flushAndDiscard();
    if (mounted) {
      showSadafSuccess(context, label: 'ذخیره شد');
      Navigator.of(context).pop();
    }
  }

  void _scheduleSave() {
    _dirtyText = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () async {
      _dirtyText = false;
      await widget.service.updateText(
        _note.id,
        title: _title.text,
        body: _body.text,
      );
    });
  }

  Future<void> _addItem() async {
    final item = await widget.service.addItem(_note.id, '');
    if (!mounted) return;
    setState(() => _items = [..._items, item]);
    _controllerFor(item);
    _focusFor(item.id).requestFocus();
  }

  Future<void> _confirmDeleteForever() async {
    final ok = await showDeleteNoteForeverSheet(
      context,
      title: _title.text.trim().isEmpty
          ? widget.entry.displayTitle
          : _title.text.trim(),
    );
    if (ok == true && mounted) {
      _trashed = true; // stop autosave/discard racing the delete
      _leaving = true;
      await widget.service.deleteForever(_note.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _menu() async {
    final action = await showNoteMenuSheet(
      context,
      pinned: _pinned,
      archived: _archived,
      trashed: _trashed,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'archive':
        setState(() => _archived = !_archived);
        await widget.service.setArchived(_note.id, _archived);
        if (mounted) {
          showSadafToast(
            context,
            message: _archived ? 'بایگانی شد' : 'از بایگانی برگشت',
          );
        }
      case 'trash':
        _saveTimer?.cancel();
        if (_dirtyText) {
          _dirtyText = false;
          await widget.service.updateText(
            _note.id,
            title: _title.text,
            body: _body.text,
          );
        }
        await widget.service.trash(_note.id);
        _trashed = true;
        _leaving = true;
        if (mounted) {
          showSadafToast(context, message: 'به سطل رفت');
          Navigator.of(context).pop();
        }
      case 'restore':
        await widget.service.restore(_note.id);
        _trashed = false;
        _leaving = true;
        if (mounted) Navigator.of(context).pop();
      case 'delete':
        await _confirmDeleteForever();
    }
  }

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: sadafText(SadafType.body, FontWeight.w400, SadafColor.ink2),
    filled: true,
    fillColor: SadafColor.field,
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
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(SadafRadius.md),
      borderSide: const BorderSide(color: SadafColor.fieldLine),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _leaving,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || _leaving) return;
      _leaving = true;
      await _flushAndDiscard();
      if (context.mounted) Navigator.of(context).pop();
    },
    child: SadafPage(
      title: _isChecklist ? 'چک‌لیست' : 'یادداشت',
      // SadafHeader keeps at most two actions: pin + menu.
      actions: [
        if (!_trashed)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: SadafSpace.s2),
            child: SadafIconButton(
              icon: _pinned ? Icons.push_pin : Icons.push_pin_outlined,
              label: _pinned ? 'برداشتن سنجاق' : 'سنجاق کردن',
              glass: true,
              onTap: () async {
                SadafHaptic.tick();
                setState(() => _pinned = !_pinned);
                await widget.service.setPinned(_note.id, _pinned);
              },
            ),
          ),
        SadafIconButton(
          icon: Icons.more_vert,
          label: 'گزینه‌ها',
          glass: true,
          onTap: _menu,
        ),
      ],
      children: [
        if (_trashed) ...[
          SadafBanner(
            icon: Icons.delete_outline,
            tone: SadafTone.warn,
            text: 'این یادداشت در سطل است.',
          ),
          const SizedBox(height: SadafSpace.s3),
          Row(
            children: [
              Expanded(
                child: SadafButton(
                  label: 'بازگردانی',
                  onTap: () async {
                    await widget.service.restore(_note.id);
                    _trashed = false;
                    _leaving = true;
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
              ),
              const SizedBox(width: SadafSpace.s3),
              Expanded(
                child: SadafButton(
                  label: 'حذف همیشگی',
                  kind: SadafButtonKind.danger,
                  onTap: _confirmDeleteForever,
                ),
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s4),
        ],
        Text(
          'عنوان',
          style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
        ),
        const SizedBox(height: SadafSpace.s1),
        TextField(
          controller: _title,
          autofocus: !_trashed && _title.text.isEmpty,
          enabled: !_trashed,
          style: sadafText(SadafType.title, FontWeight.w700),
          decoration: _fieldDecoration('عنوان'),
          onChanged: (_) => _scheduleSave(),
        ),
        const SizedBox(height: SadafSpace.s4),
        if (!_isChecklist)
          TextField(
            controller: _body,
            enabled: !_trashed,
            maxLines: null,
            minLines: 10,
            style: sadafText(SadafType.body, FontWeight.w500),
            decoration: _fieldDecoration('متن یادداشت…'),
            onChanged: (_) => _scheduleSave(),
          )
        else
          _checklist(),
        const SizedBox(height: SadafSpace.s3),
        Text(
          'آخرین ویرایش: ${noteUpdatedLabel(_note.updatedAt)}',
          style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
        ),
        const SizedBox(height: SadafSpace.s4),
        if (!_trashed) SadafButton(label: 'ذخیره', onTap: _saveAndLeave),
      ],
    ),
  );

  Widget _checklist() => Container(
    decoration: BoxDecoration(
      color: SadafColor.surface,
      borderRadius: BorderRadius.circular(SadafRadius.lg),
      border: Border.all(color: SadafColor.edge),
      boxShadow: const [SadafShadow.surface],
    ),
    child: Column(
      children: [
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _items.length,
          proxyDecorator: (child, index, animation) {
            if (sadafReduceMotion(context)) return child;
            return AnimatedBuilder(
              animation: animation,
              builder: (context, child) => Transform.scale(
                scale: 1 + 0.02 * animation.value,
                child: Material(
                  color: SadafColor.row,
                  elevation: 6 * animation.value,
                  borderRadius: BorderRadius.circular(SadafRadius.md),
                  child: child,
                ),
              ),
              child: child,
            );
          },
          onReorderItem: (oldIndex, newIndex) async {
            SadafHaptic.tick();
            setState(() {
              final item = _items.removeAt(oldIndex);
              _items.insert(newIndex, item);
            });
            await widget.service.reorderItems(
              _note.id,
              _items.map((i) => i.id).toList(),
            );
          },
          itemBuilder: (context, index) => _checklistRow(index),
        ),
        if (!_trashed) ...[
          if (_items.isNotEmpty)
            const Divider(height: 1, color: SadafColor.line),
          Semantics(
            button: true,
            label: 'افزودن مورد',
            child: InkWell(
              onTap: _addItem,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(SadafRadius.lg),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SadafSpace.s4,
                  vertical: SadafSpace.s3,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.add,
                      size: 20,
                      color: SadafColor.accentText,
                    ),
                    const SizedBox(width: SadafSpace.s2),
                    Text(
                      'افزودن مورد',
                      style: sadafText(
                        SadafType.body,
                        FontWeight.w700,
                        SadafColor.accentText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _checklistRow(int index) {
    final item = _items[index];
    final controller = _controllerFor(item);
    return Container(
      key: ValueKey(item.id),
      constraints: const BoxConstraints(minHeight: SadafSize.row),
      padding: const EdgeInsets.symmetric(
        horizontal: SadafSpace.s3,
        vertical: SadafSpace.s1,
      ),
      decoration: BoxDecoration(
        border: index == 0
            ? null
            : const Border(top: BorderSide(color: SadafColor.line)),
      ),
      child: Row(
        children: [
          _CheckBox(
            value: item.done,
            label: controller.text.isEmpty ? 'مورد چک‌لیست' : controller.text,
            onChanged: _trashed
                ? null
                : (v) async {
                    SadafHaptic.tick();
                    setState(() {
                      _items[index] = item.copyWith(done: v);
                    });
                    await widget.service.setItemDone(item.id, v);
                  },
          ),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: _focusFor(item.id),
              enabled: !_trashed,
              style:
                  sadafText(
                    SadafType.body,
                    FontWeight.w500,
                    item.done ? SadafColor.ink2 : SadafColor.ink,
                  ).copyWith(
                    decoration: item.done ? TextDecoration.lineThrough : null,
                  ),
              decoration: const InputDecoration(
                hintText: 'مورد چک‌لیست',
                border: InputBorder.none,
              ),
              onChanged: (v) {
                setState(() {}); // checkbox label follows text
                final write = widget.service.updateItemText(item.id, v);
                _pendingItemWrites.add(write);
                write.whenComplete(() => _pendingItemWrites.remove(write));
              },
              onSubmitted: (_) => _addItem(),
            ),
          ),
          if (!_trashed) ...[
            Semantics(
              label:
                  'جابه‌جایی ${item.itemText.isEmpty ? 'مورد' : item.itemText}؛ '
                  'نگه دار و بکش',
              child: ReorderableDragStartListener(
                index: index,
                child: const SizedBox(
                  width: 48,
                  height: 48,
                  child: Icon(
                    Icons.drag_handle,
                    size: 20,
                    color: SadafColor.ink2,
                  ),
                ),
              ),
            ),
            SadafIconButton(
              icon: Icons.close,
              label: 'حذف مورد',
              onTap: () async {
                setState(
                  () => _items = _items.where((i) => i.id != item.id).toList(),
                );
                await widget.service.deleteItem(item.id);
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Square Sadaf checkbox for checklist rows (prototype N03).
class _CheckBox extends StatelessWidget {
  const _CheckBox({
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final bool value;
  final String label;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SadafTapTarget(
    semanticLabel: label,
    checked: value,
    radius: SadafRadius.sm,
    onTap: onChanged == null ? null : () => onChanged!(!value),
    child: SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: AnimatedContainer(
          duration: sadafDuration(context, SadafMotionToken.mid),
          curve: SadafMotionToken.easePop,
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: value ? SadafColor.accent : Colors.transparent,
            borderRadius: BorderRadius.circular(SadafRadius.sm),
            border: Border.all(
              color: value ? SadafColor.accent : SadafColor.ink2,
              width: 2,
            ),
          ),
          child: value
              ? const Icon(Icons.check, size: 18, color: SadafColor.on)
              : null,
        ),
      ),
    ),
  );
}
