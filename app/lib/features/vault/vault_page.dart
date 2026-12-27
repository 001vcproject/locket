// Vault screens V01-V07, Sadaf Phase 2 Stage 7 (R-092).
// Layout, copy and motion follow prototype/redesign (SCREENS.md
// V01-V07, MOTION.md #9): search + filter chips, live TOTP strip,
// grouped rows, frost reveal, TOTP digit drop + ring, copy check.
// Logic is untouched: vault.dart / totp.dart / password_tools.dart,
// no separate vault lock (R-037), secrets masked with fixed dots,
// reveal auto-hides, copy clears the clipboard after the owner's
// setting, screenshot guard held on detail/editor. Codes and data
// come from real logic only; no prototype sample data.
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/secure_window.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import 'password_tools.dart';
import 'totp.dart';
import 'vault.dart';

/// How long a revealed secret stays visible before it hides
/// itself again (step 7.2). Backgrounding hides it at once.
/// Kept at the existing 30 s (owner security behaviour) even
/// though the prototype state text says 10 s; the on-screen
/// text shows the real value.
const vaultRevealTimeout = Duration(seconds: 30);

IconData vaultKindIcon(VaultKind kind) => switch (kind) {
  VaultKind.password => Icons.key_outlined,
  VaultKind.token => Icons.shield_outlined,
  VaultKind.totp => Icons.schedule_outlined,
};

/// V07 confirm sheet (trash / delete forever / similar item).
Future<bool?> showVaultConfirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String actionLabel,
  bool danger = false,
}) => showSadafSheet<bool>(
  context,
  semanticLabel: title,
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
          Text(title, style: sadafText(SadafType.title, FontWeight.w800)),
          const SizedBox(height: SadafSpace.s2),
          Text(
            body,
            style: sadafText(SadafType.body, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: actionLabel,
            kind: danger ? SadafButtonKind.danger : SadafButtonKind.primary,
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

/// V06 item menu sheet. Returns 'copy', 'favorite', 'trash',
/// 'restore' or 'delete'. Copy stays reachable from the list
/// (prototype rows show only chevron/star; nothing dropped).
Future<String?> showVaultMenuSheet(
  BuildContext context, {
  required VaultEntry entry,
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
              if (!entry.trashed) ...[
                if (entry.kind != VaultKind.totp || entry.totpValid)
                  SadafRow(
                    title: 'کپی ${entry.kind.label}',
                    icon: Icons.copy_outlined,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop('copy'),
                  ),
                SadafRow(
                  title: entry.item.favorite
                      ? 'برداشتن از علاقه‌مندی‌ها'
                      : 'افزودن به علاقه‌مندی‌ها',
                  icon: entry.item.favorite ? Icons.star : Icons.star_outline,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('favorite'),
                ),
                SadafRow(
                  title: 'انتقال به سطل',
                  icon: Icons.delete_outline,
                  tone: SadafTone.neg,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('trash'),
                ),
              ] else ...[
                SadafRow(
                  title: 'بازگردانی',
                  icon: Icons.restore_outlined,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('restore'),
                ),
                SadafRow(
                  title: 'حذف همیشگی',
                  icon: Icons.delete_forever_outlined,
                  tone: SadafTone.neg,
                  showChevron: true,
                  onTap: () => Navigator.of(sheetContext).pop('delete'),
                ),
              ],
            ],
          ),
        ],
      ),
    ),
  ),
);

/// Vault tab (V01): real passwords, tokens and live TOTP codes
/// from the encrypted database. No separate vault lock (R-037).
class VaultPage extends StatefulWidget {
  const VaultPage({super.key, this.database, this.clipboard, this.now});

  final LocketDatabase? database;

  /// Injectable clock for tests; when set, the countdown does
  /// not tick on its own.
  final DateTime Function()? now;

  /// Injectable for tests; defaults to the shared clipboard.
  final VaultClipboard? clipboard;

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  final _addButtonKey = GlobalKey();
  VaultFilter _filter = VaultFilter.all;
  String _query = '';
  List<VaultEntry> _entries = const [];
  bool _loading = true;
  // Step 10.2: ticking clock is a notifier scoped to the code
  // rows; the old setState rebuilt the whole vault page at 5fps
  // (including while the tab was hidden).
  late final ValueNotifier<DateTime> _now;
  Timer? _ticker;
  Timer? _searchDebounce;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();

  VaultService? get _service =>
      widget.database == null ? null : VaultService(widget.database!);

  VaultClipboard get _clipboard => widget.clipboard ?? vaultClipboard;

  /// Copy without ever putting the value in the feedback text.
  Future<void> _copy(String value, String label) async {
    try {
      final delay = await _clipboard.copy(value);
      if (!mounted) return;
      _toast(
        '$label کپی شد؛ کلیپ‌بورد پس از '
        '${toPersianDigits('${delay.inSeconds}')} ثانیه پاک می‌شود',
      );
    } catch (_) {
      // Clipboard failure must say so, never echo the value
      // (phase-7 audit).
      if (mounted) _toast('کپی انجام نشد');
    }
  }

  /// Fresh clock for copying a live code: the ticking [_now]
  /// can be a period stale right after resuming the app, which
  /// copied an expired code (phase-7 audit).
  DateTime get _freshNow => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _now = ValueNotifier(widget.now?.call() ?? DateTime.now());
    _reload();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    _now.dispose();
    super.dispose();
  }

  /// Tick the countdown only while a live TOTP row is visible
  /// (and never under an injected test clock).
  void _syncTicker() {
    final needsTick =
        widget.now == null &&
        _entries.any((e) => e.kind == VaultKind.totp && !e.trashed);
    if (needsTick && _ticker == null) {
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        // Hidden tab / covered route: do not tick (10.2).
        if (!TickerMode.valuesOf(context).enabled) return;
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        _now.value = DateTime.now();
      });
    } else if (!needsTick) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  int _reloadGeneration = 0;

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    // Rapid typing/filter taps race: only the newest reload may
    // land, or a slow earlier query overwrites fresh results
    // (phase-7 audit).
    final generation = ++_reloadGeneration;
    final List<VaultEntry> entries;
    try {
      entries = await service.list(filter: _filter, query: _query);
    } catch (_) {
      // The database can close under us when auto-lock fires
      // with a pushed page open (phase-7 audit); the reload
      // after that page pops must not throw unhandled.
      if (mounted && generation == _reloadGeneration) {
        setState(() => _loading = false);
      }
      return;
    }
    if (!mounted || generation != _reloadGeneration) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
    _syncTicker();
  }

  void _toast(String message) => showSadafToast(context, message: message);

  Future<void> _openDetail(VaultEntry entry) async {
    final service = _service;
    if (service == null) return;
    await Navigator.of(context).push(
      SadafPageRoute<void>(
        builder: (_) => VaultDetailPage(
          service: service,
          itemId: entry.item.id,
          clipboard: _clipboard,
          now: widget.now,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _openEditor({VaultKind kind = VaultKind.password}) async {
    final service = _service;
    if (service == null) return;
    await Navigator.of(context).push(
      SadafAddMorphRoute<void>(
        sourceRect: sadafRectOf(_addButtonKey.currentContext),
        builder: (_) => VaultEditorPage(service: service, initialKind: kind),
      ),
    );
    await _reload();
  }

  Future<void> _act(Future<void> Function(VaultService s) action) async {
    final service = _service;
    if (service == null) return;
    await action(service);
    await _reload();
  }

  Future<void> _confirmDeleteForever(VaultEntry entry) async {
    final ok = await showVaultConfirmSheet(
      context,
      title: 'حذف همیشگی؟',
      body: '«${entry.item.title}» برای همیشه حذف می‌شود و برگشتی ندارد.',
      actionLabel: 'حذف همیشگی',
      danger: true,
    );
    if (ok == true) {
      await _act((s) => s.deleteForever(entry.item.id));
      if (mounted) _toast('برای همیشه حذف شد');
    }
  }

  Future<void> _menu(VaultEntry entry) async {
    final action = await showVaultMenuSheet(context, entry: entry);
    if (!mounted || action == null) return;
    switch (action) {
      case 'copy':
        // A TOTP row copies the live code, never the seed.
        // R-097 M32: list rows are projections without the
        // secret; fetch the full row only for this copy.
        final full = entry.kind == VaultKind.totp
            ? null
            : await _service?.get(entry.item.id);
        await _copy(
          entry.kind == VaultKind.totp
              ? totpAt(entry.totpConfig!, _freshNow).code
              : (full?.item.secret ?? ''),
          entry.kind.label,
        );
      case 'favorite':
        await _act((s) => s.setFavorite(entry.item.id, !entry.item.favorite));
      case 'trash':
        await _act((s) => s.trash(entry.item.id));
        if (mounted) _toast('به سطل رفت');
      case 'restore':
        await _act((s) => s.restore(entry.item.id));
        if (mounted) _toast('برگشت');
      case 'delete':
        await _confirmDeleteForever(entry);
    }
  }

  static const _filters = <(VaultFilter, String)>[
    (VaultFilter.all, 'همه'),
    (VaultFilter.favorites, 'علاقه‌مندی‌ها'),
    (VaultFilter.passwords, 'رمزها'),
    (VaultFilter.tokens, 'توکن‌ها'),
    (VaultFilter.totp, 'کدها'),
    (VaultFilter.trash, 'سطل'),
  ];

  String get _emptyMessage => switch (_filter) {
    VaultFilter.all =>
      _query.isEmpty
          ? 'هنوز چیزی در گاوصندوق نیست. با دکمه زیر اولین رمز را اضافه کن.'
          : 'چیزی با این جست‌وجو پیدا نشد.',
    VaultFilter.favorites => 'مورد علاقه‌ای نیست.',
    VaultFilter.passwords => 'رمزی نیست.',
    VaultFilter.tokens => 'توکنی نیست.',
    VaultFilter.totp => 'کد یک‌بارمصرفی نیست.',
    VaultFilter.trash => 'سطل خالی است.',
  };

  /// V02 kind picker sheet.
  Future<void> _addSheet() async {
    final kind = await showSadafSheet<VaultKind>(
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
                    title: 'رمز جدید',
                    icon: Icons.key_outlined,
                    showChevron: true,
                    onTap: () =>
                        Navigator.of(sheetContext).pop(VaultKind.password),
                  ),
                  SadafRow(
                    title: 'توکن جدید',
                    icon: Icons.shield_outlined,
                    showChevron: true,
                    onTap: () =>
                        Navigator.of(sheetContext).pop(VaultKind.token),
                  ),
                  SadafRow(
                    title: 'کد یک‌بارمصرف جدید',
                    icon: Icons.schedule_outlined,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop(VaultKind.totp),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (kind != null) await _openEditor(kind: kind);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final totpEntries =
        _entries
            .where((e) => e.kind == VaultKind.totp && !e.trashed && e.totpValid)
            .toList()
          ..sort(
            (a, b) =>
                (b.item.favorite ? 1 : 0).compareTo(a.item.favorite ? 1 : 0),
          );
    final showStrip =
        _filter == VaultFilter.all &&
        _query.isEmpty &&
        !_loading &&
        totpEntries.isNotEmpty;
    return Stack(
      children: [
        // Audit M10: slivers so vault rows build lazily.
        CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              'گاوصندوق',
                              style: sadafText(SadafType.h, FontWeight.w800),
                            ),
                          ),
                        ),
                        SadafIconButton(
                          icon: Icons.search,
                          label: 'جست‌وجو',
                          glass: true,
                          onTap: _searchFocus.requestFocus,
                        ),
                      ],
                    ),
                    const SizedBox(height: SadafSpace.s4),
                    TextField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      style: sadafText(SadafType.body, FontWeight.w500),
                      decoration: InputDecoration(
                        hintText: 'جست‌وجو در گاوصندوق',
                        hintStyle: sadafText(
                          SadafType.body,
                          FontWeight.w400,
                          SadafColor.ink2,
                        ),
                        filled: true,
                        fillColor: SadafColor.field,
                        constraints: const BoxConstraints(
                          minHeight: SadafSize.btn,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: SadafSpace.s4,
                          vertical: SadafSpace.s3,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(SadafRadius.md),
                          borderSide: const BorderSide(
                            color: SadafColor.fieldLine,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(SadafRadius.md),
                          borderSide: const BorderSide(
                            color: SadafColor.accent,
                            width: 2,
                          ),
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
                        // Debounced (10.2): full list load per keystroke
                        // before; generation guard already drops stale.
                        _searchDebounce?.cancel();
                        _searchDebounce = Timer(
                          const Duration(milliseconds: 250),
                          _reload,
                        );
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
                                SadafHaptic.tick();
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
                    if (showStrip) ...[
                      Text(
                        'کدهای یک‌بارمصرف',
                        style: sadafText(SadafType.title, FontWeight.w800),
                      ),
                      const SizedBox(height: SadafSpace.s3),
                      _totpStrip(totpEntries),
                      const SizedBox(height: SadafSpace.s4),
                    ],
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, wide ? 32 : 110),
              sliver: _loading
                  ? const SliverToBoxAdapter(child: SadafSkeleton(bars: 3))
                  : _entries.isEmpty
                  ? SliverToBoxAdapter(
                      child: SadafEmptyState(
                        icon: _filter == VaultFilter.trash
                            ? Icons.delete_outline
                            : Icons.lock_outline,
                        message: _emptyMessage,
                      ),
                    )
                  : SadafSliverList(
                      itemCount: _entries.length,
                      itemBuilder: (_, i) => _vaultRow(_entries[i]),
                    ),
            ),
          ],
        ),
        Positioned(
          left: 20,
          bottom: wide ? 24 : 100,
          child: SadafAddButton(
            key: _addButtonKey,
            label: 'افزودن',
            onTap: _service == null ? null : _addSheet,
          ),
        ),
      ],
    );
  }

  /// Live TOTP strip (V01, filter همه): tap copies the code
  /// (never the seed); screenshot guard is already active on
  /// the vault tab.
  Widget _totpStrip(List<VaultEntry> codes) => LayoutBuilder(
    builder: (context, constraints) => SizedBox(
      height: 144,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: codes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final e = codes[i];
          // Audit L-14: the single semantics label carries the code
          // digit by digit in Persian (child semantics excluded).
          const fa = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
          final spoken = totpAt(e.totpConfig!, _freshNow).code
              .split('')
              .map((c) => int.tryParse(c) == null ? c : fa[int.parse(c)])
              .join(' ');
          return SizedBox(
            // R-097 visual audit: a single code fills the strip
            // instead of leaving a void beside a 196dp card.
            width: codes.length == 1 ? constraints.maxWidth : 196,
            child: SadafPressable(
              semanticLabel: 'کپی کد یک‌بارمصرف ${e.item.title}، $spoken',
              onTap: () =>
                  _copy(totpAt(e.totpConfig!, _freshNow).code, 'کد یک‌بارمصرف'),
              child: Container(
                padding: const EdgeInsets.all(SadafSpace.s4),
                decoration: BoxDecoration(
                  color: SadafColor.row,
                  borderRadius: BorderRadius.circular(SadafRadius.lg),
                  border: Border.all(color: SadafColor.edge),
                  boxShadow: const [SadafShadow.surface],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sadafText(
                        SadafType.sm,
                        FontWeight.w600,
                        SadafColor.ink2,
                      ),
                    ),
                    const Spacer(),
                    ValueListenableBuilder<DateTime>(
                      valueListenable: _now,
                      builder: (_, now, _) => _TotpDigits(
                        config: e.totpConfig!,
                        now: now,
                        fontSize: 26,
                      ),
                    ),
                    const SizedBox(height: SadafSpace.s2),
                    Row(
                      children: [
                        const Icon(
                          Icons.copy_outlined,
                          size: 18,
                          color: SadafColor.ink2,
                        ),
                        const Spacer(),
                        ValueListenableBuilder<DateTime>(
                          valueListenable: _now,
                          builder: (_, now, _) =>
                              _TotpRing(config: e.totpConfig!, now: now),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );

  Widget _vaultRow(VaultEntry entry) {
    final item = entry.item;
    final invalidTotp =
        entry.kind == VaultKind.totp && !entry.trashed && !entry.totpValid;
    return SadafPressable(
      semanticLabel: item.title,
      onTap: () => _openDetail(entry),
      onLongPress: () => _menu(entry),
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
                vaultKindIcon(entry.kind),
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
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sadafText(SadafType.body, FontWeight.w600),
                  ),
                  Text(
                    invalidTotp ? 'کلید یک‌بارمصرف معتبر نیست' : entry.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: sadafText(
                      SadafType.cap,
                      FontWeight.w400,
                      invalidTotp ? SadafColor.neg : SadafColor.ink2,
                    ),
                  ),
                  if (entry.kind != VaultKind.totp)
                    Semantics(
                      label: '${entry.kind.label} پنهان است',
                      child: ExcludeSemantics(
                        child: Text(
                          entry.maskedSecret,
                          style: sadafText(
                            SadafType.cap,
                            FontWeight.w400,
                            SadafColor.ink2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (item.favorite && !entry.trashed)
              Semantics(
                label: 'علاقه‌مندی',
                child: const Icon(
                  Icons.star_outline,
                  size: 20,
                  color: SadafColor.ink,
                ),
              )
            else
              const Icon(Icons.chevron_right, size: 20, color: SadafColor.ink2),
          ],
        ),
      ),
    );
  }
}

/// Frost reveal (MOTION.md #9): the frost pane wipes away from
/// the left edge; hidden state shows fixed dots on an opaque
/// pane and the secret is not in the tree at all. Reduced
/// motion switches instantly.
class _FrostSecret extends StatefulWidget {
  const _FrostSecret({
    required this.secret,
    required this.masked,
    required this.revealed,
    required this.kindLabel,
  });
  final String secret;
  final String masked;
  final bool revealed;
  final String kindLabel;
  @override
  State<_FrostSecret> createState() => _FrostSecretState();
}

class _FrostSecretState extends State<_FrostSecret>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 463),
    value: widget.revealed ? 1 : 0,
  );

  @override
  void didUpdateWidget(_FrostSecret old) {
    super.didUpdateWidget(old);
    if (old.revealed == widget.revealed) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = widget.revealed ? 1 : 0;
    } else if (widget.revealed) {
      _c.forward(from: 0);
    } else {
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 64),
    decoration: BoxDecoration(
      color: SadafColor.field,
      borderRadius: BorderRadius.circular(SadafRadius.md),
      border: Border.all(color: SadafColor.fieldLine),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(SadafRadius.md),
      child: SizedBox(
        height: 64,
        child: Stack(
          children: [
            if (widget.revealed)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SadafSpace.s4,
                  vertical: SadafSpace.s3,
                ),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  // Plain Text, not SelectableText (phase-7 audit):
                  // selection copy bypassed clipboard auto-clear.
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      widget.secret,
                      style: sadafText(SadafType.body, FontWeight.w600),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ),
              ),
            AnimatedBuilder(
              animation: _c,
              builder: (_, _) {
                final t = Curves.easeOut.transform(_c.value);
                if (t >= 1) return const SizedBox.shrink();
                return Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerRight,
                    widthFactor: 1 - t,
                    child: Container(
                      color: SadafColor.track,
                      padding: const EdgeInsets.symmetric(
                        horizontal: SadafSpace.s4,
                      ),
                      alignment: AlignmentDirectional.centerStart,
                      child: widget.revealed
                          ? const SizedBox.shrink()
                          : Semantics(
                              label: '${widget.kindLabel} پنهان است',
                              child: ExcludeSemantics(
                                child: Text(
                                  widget.masked,
                                  style: sadafText(
                                    SadafType.body,
                                    FontWeight.w600,
                                    SadafColor.ink2,
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

/// Copy button whose icon becomes a check for 1.2 s
/// (MOTION.md #9). Copy itself is the caller's logic.
class _CopyButton extends StatefulWidget {
  const _CopyButton({required this.label, required this.onCopy});
  final String label;
  final Future<void> Function() onCopy;
  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SadafButton(
    label: widget.label,
    icon: _copied ? Icons.check : Icons.copy_outlined,
    onTap: () async {
      SadafHaptic.success();
      await widget.onCopy();
      if (!mounted) return;
      setState(() => _copied = true);
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 1200), () {
        if (mounted) setState(() => _copied = false);
      });
    },
  );
}

/// TOTP digits in Persian, grouped, dropping in with 30 ms
/// stagger on period rollover (MOTION.md #9). Code comes from
/// real TOTP logic; reduced motion shows it instantly.
class _TotpDigits extends StatelessWidget {
  const _TotpDigits({
    required this.config,
    required this.now,
    this.fontSize = 30,
  });
  final TotpConfig config;
  final DateTime now;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final code = totpAt(config, now);
    final reduce = MediaQuery.disableAnimationsOf(context);
    final periodIndex =
        now.millisecondsSinceEpoch ~/ (config.periodSeconds * 1000);
    final digits = code.code.split('');
    final half = digits.length ~/ 2;
    Widget digit(int i) {
      final text = Text(
        toPersianDigits(digits[i]),
        style: sadafText(fontSize, FontWeight.w800),
      );
      if (reduce) return text;
      return TweenAnimationBuilder<double>(
        key: ValueKey('totp-$periodIndex-$i-${digits[i]}'),
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 320 + i * 30),
        curve: Curves.easeOut,
        builder: (_, t, child) {
          final local = ((t * (320 + i * 30) - i * 30) / 320).clamp(0.0, 1.0);
          return Opacity(
            opacity: local,
            child: Transform.translate(
              offset: Offset(0, -0.6 * fontSize * (1 - local)),
              child: child,
            ),
          );
        },
        child: text,
      );
    }

    return Semantics(
      label:
          'کد یک‌بارمصرف '
          '${toPersianDigits(digits.join(' '))}، '
          '${toPersianDigits('${code.secondsRemaining}')} ثانیه مانده',
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < digits.length; i++) ...[
                  if (i == half) const SizedBox(width: 14),
                  digit(i),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Countdown ring depleting continuously; red under 6 s.
class _TotpRing extends StatelessWidget {
  const _TotpRing({required this.config, required this.now, this.size = 28});
  final TotpConfig config;
  final DateTime now;
  final double size;

  @override
  Widget build(BuildContext context) {
    final code = totpAt(config, now);
    final urgent = code.secondsRemaining < 6;
    final color = urgent ? SadafColor.neg : SadafColor.accent;
    return SizedBox(
      width: size,
      height: size,
      child: CircularProgressIndicator(
        value: code.fractionRemaining,
        strokeWidth: 4,
        color: color,
        backgroundColor: SadafColor.track,
      ),
    );
  }
}

/// Live TOTP code with countdown ring (step 7.3), kept for
/// other surfaces. Digits Persian and grouped; copies are the
/// caller's job and always copy the code, never the seed.
class TotpCodeView extends StatelessWidget {
  const TotpCodeView({
    super.key,
    required this.config,
    required this.now,
    this.big = false,
  });

  final TotpConfig config;
  final DateTime now;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final code = totpAt(config, now);
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _TotpDigits(config: config, now: now, fontSize: big ? 30 : 20),
          const SizedBox(width: SadafSpace.s2),
          _TotpRing(config: config, now: now, size: big ? 30 : 24),
          const SizedBox(width: SadafSpace.s1),
          Text(
            '${toPersianDigits('${code.secondsRemaining}')} ثانیه',
            style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
          ),
        ],
      ),
    );
  }
}

/// Vault item detail (V03): masked by default; the eye reveals
/// for [vaultRevealTimeout] and backgrounding hides at once
/// (step 7.2). Copy clears the clipboard after the owner's
/// setting. Trashed items open read-only with restore /
/// delete-forever and no reveal or copy.
class VaultDetailPage extends StatefulWidget {
  const VaultDetailPage({
    super.key,
    required this.service,
    required this.itemId,
    this.clipboard,
    this.revealTimeout = vaultRevealTimeout,
    this.now,
  });

  final VaultService service;
  final String itemId;
  final VaultClipboard? clipboard;
  final Duration revealTimeout;

  /// Injectable clock for tests; when set, no self-ticking.
  final DateTime Function()? now;

  @override
  State<VaultDetailPage> createState() => _VaultDetailPageState();
}

class _VaultDetailPageState extends State<VaultDetailPage>
    with WidgetsBindingObserver {
  VaultEntry? _entry;
  bool _loading = true;
  bool _revealed = false;
  Timer? _hideTimer;
  late DateTime _now;
  Timer? _ticker;

  VaultClipboard get _clipboard => widget.clipboard ?? vaultClipboard;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Screenshot/recents block on this page itself (phase-7
    // audit): the shell only holds it while the vault tab is
    // selected, but detail also opens from Home search where
    // another tab is selected. Holders are counted.
    SecureWindow.acquire();
    _now = widget.now?.call() ?? DateTime.now();
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SecureWindow.release();
    _hideTimer?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App switcher, lock screen, another app: hide immediately
    // so the secret is not sitting in the recents preview.
    if (state != AppLifecycleState.resumed) {
      _hide();
    } else if (mounted) {
      setState(() => _now = widget.now?.call() ?? DateTime.now());
    }
  }

  void _hide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_revealed && mounted) setState(() => _revealed = false);
  }

  void _toggleReveal() {
    if (_revealed) {
      _hide();
      return;
    }
    SadafHaptic.tick();
    setState(() => _revealed = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(widget.revealTimeout, _hide);
  }

  Future<void> _copy(String value, String label) async {
    try {
      final delay = await _clipboard.copy(value);
      if (!mounted) return;
      _toast(
        '$label کپی شد؛ کلیپ‌بورد پس از '
        '${toPersianDigits('${delay.inSeconds}')} ثانیه پاک می‌شود',
      );
    } catch (_) {
      if (mounted) _toast('کپی انجام نشد');
    }
  }

  Future<void> _reload() async {
    final VaultEntry? entry;
    try {
      entry = await widget.service.get(widget.itemId);
    } catch (_) {
      // Database closed by auto-lock under this page; the lock
      // navigation owns what happens next (phase-7 audit).
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!mounted) return;
    setState(() {
      _entry = entry;
      _loading = false;
    });
    final needsTick =
        widget.now == null &&
        entry != null &&
        entry.kind == VaultKind.totp &&
        !entry.trashed;
    if (needsTick && _ticker == null) {
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    } else if (!needsTick) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  void _toast(String message) => showSadafToast(context, message: message);

  Future<void> _confirmTrash(VaultEntry entry) async {
    final ok = await showVaultConfirmSheet(
      context,
      title: 'انتقال به سطل؟',
      body: '«${entry.item.title}» به سطل می‌رود و از آنجا قابل برگرداندن است.',
      actionLabel: 'انتقال به سطل',
    );
    if (ok == true && mounted) {
      await widget.service.trash(entry.item.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _confirmDeleteForever(VaultEntry entry) async {
    final ok = await showVaultConfirmSheet(
      context,
      title: 'حذف همیشگی؟',
      body: '«${entry.item.title}» برای همیشه حذف می‌شود و برگشتی ندارد.',
      actionLabel: 'حذف همیشگی',
      danger: true,
    );
    if (ok == true && mounted) {
      await widget.service.deleteForever(entry.item.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _menu(VaultEntry entry) async {
    final action = await showVaultMenuSheet(context, entry: entry);
    if (!mounted || action == null) return;
    switch (action) {
      case 'copy':
        await _copy(
          entry.kind == VaultKind.totp
              ? totpAt(
                  entry.totpConfig!,
                  widget.now?.call() ?? DateTime.now(),
                ).code
              : entry.item.secret,
          entry.kind.label,
        );
      case 'favorite':
        await widget.service.setFavorite(entry.item.id, !entry.item.favorite);
        await _reload();
      case 'trash':
        await _confirmTrash(entry);
      case 'restore':
        await widget.service.restore(entry.item.id);
        if (mounted) {
          _toast('برگشت');
          Navigator.of(context).pop();
        }
      case 'delete':
        await _confirmDeleteForever(entry);
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    return SadafPage(
      title: entry?.item.title ?? 'گاوصندوق',
      caption: entry?.kind.label,
      actions: [
        if (entry != null)
          SadafIconButton(
            icon: Icons.more_vert,
            label: 'گزینه‌ها',
            glass: true,
            onTap: () => _menu(entry),
          ),
      ],
      children: [
        if (_loading)
          const SadafSkeleton(bars: 3)
        else if (entry == null)
          const SadafEmptyState(
            icon: Icons.lock_outline,
            message: 'این مورد دیگر نیست.',
          )
        else ...[
          if (entry.trashed) ...[
            const SadafBanner(
              icon: Icons.delete_outline,
              tone: SadafTone.warn,
              text: 'این مورد در سطل است.',
            ),
            const SizedBox(height: SadafSpace.s4),
          ],
          if (entry.kind == VaultKind.totp && !entry.trashed)
            _totpHero(entry)
          else
            _secretCard(entry),
          const SizedBox(height: SadafSpace.s4),
          SadafList(
            children: [
              if ((entry.item.username ?? '').isNotEmpty)
                _copyableRow(
                  'نام کاربری',
                  entry.item.username!,
                  canCopy: !entry.trashed,
                ),
              if ((entry.item.url ?? '').isNotEmpty)
                _copyableRow('نشانی', entry.item.url!, canCopy: !entry.trashed),
              _plainRow('یادداشت', entry.item.notes ?? '-'),
              if ((entry.item.totpIssuer ?? '').isNotEmpty)
                _plainRow('سرویس‌دهنده', entry.item.totpIssuer!),
            ],
          ),
          const SizedBox(height: SadafSpace.s4),
          if (!entry.trashed)
            SadafButton(
              label: 'ویرایش',
              kind: SadafButtonKind.secondary,
              onTap: () async {
                // Do not leave the secret revealed under the
                // editor (phase-7 audit).
                _hide();
                await Navigator.of(context).push(
                  SadafPageRoute<void>(
                    builder: (_) => VaultEditorPage(
                      service: widget.service,
                      item: entry.item,
                      now: widget.now,
                    ),
                  ),
                );
                await _reload();
              },
            )
          else ...[
            SadafButton(
              label: 'بازگردانی',
              onTap: () async {
                await widget.service.restore(entry.item.id);
                if (context.mounted) {
                  _toast('برگشت');
                  Navigator.of(context).pop();
                }
              },
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'حذف همیشگی',
              kind: SadafButtonKind.danger,
              onTap: () => _confirmDeleteForever(entry),
            ),
          ],
        ],
      ],
    );
  }

  Widget _card({required List<Widget> children}) => Container(
    padding: const EdgeInsets.all(SadafSpace.s4),
    decoration: BoxDecoration(
      color: SadafColor.surface,
      borderRadius: BorderRadius.circular(SadafRadius.xl),
      border: Border.all(color: SadafColor.edge),
      boxShadow: const [SadafShadow.surface],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  Widget _secretCard(VaultEntry entry) {
    final revealed = _revealed && !entry.trashed;
    return _card(
      children: [
        Text(
          entry.kind.label,
          style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
        ),
        const SizedBox(height: SadafSpace.s2),
        Row(
          children: [
            Expanded(
              child: _FrostSecret(
                secret: entry.item.secret,
                masked: entry.maskedSecret,
                revealed: revealed,
                kindLabel: entry.kind.label,
              ),
            ),
            if (!entry.trashed) ...[
              const SizedBox(width: SadafSpace.s2),
              Tooltip(
                message: revealed ? 'پنهان کردن' : 'نمایش',
                child: SadafIconButton(
                  icon: revealed
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  label: revealed ? 'پنهان کردن' : 'نمایش',
                  onTap: _toggleReveal,
                ),
              ),
            ],
          ],
        ),
        if (revealed) ...[
          const SizedBox(height: SadafSpace.s2),
          Text(
            'پس از ${toPersianDigits('${widget.revealTimeout.inSeconds}')} '
            'ثانیه خودش پنهان می‌شود',
            style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
          ),
        ],
        if (!entry.trashed) ...[
          const SizedBox(height: SadafSpace.s4),
          Tooltip(
            message: 'کپی ${entry.kind.label}',
            child: _CopyButton(
              label: 'کپی ${entry.kind.label}',
              onCopy: () => _copy(entry.item.secret, entry.kind.label),
            ),
          ),
        ],
      ],
    );
  }

  /// Live TOTP hero; copies the code, seed never shown (7.3).
  Widget _totpHero(VaultEntry entry) {
    if (!entry.totpValid) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SadafBanner(
            icon: Icons.warning_amber_outlined,
            tone: SadafTone.neg,
            text: 'کلید یک‌بارمصرف معتبر نیست؛ مورد را ویرایش کن.',
          ),
        ],
      );
    }
    final config = entry.totpConfig!;
    final code = totpAt(config, _now);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          children: [
            Center(
              child: _TotpDigits(config: config, now: _now, fontSize: 34),
            ),
            const SizedBox(height: SadafSpace.s2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${toPersianDigits('${code.secondsRemaining}')} ثانیه مانده',
                  style: sadafText(
                    SadafType.sm,
                    FontWeight.w500,
                    SadafColor.ink2,
                  ),
                ),
                const SizedBox(width: SadafSpace.s2),
                _TotpRing(config: config, now: _now),
              ],
            ),
            const SizedBox(height: SadafSpace.s4),
            Tooltip(
              message: 'کپی کد یک‌بارمصرف',
              child: _CopyButton(
                label: 'کپی کد یک‌بارمصرف',
                onCopy: () => _copy(
                  totpAt(config, widget.now?.call() ?? DateTime.now()).code,
                  'کد یک‌بارمصرف',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: SadafSpace.s3),
        Text(
          'کد با ساعت دستگاه ساخته می‌شود؛ اگر ساعت دستگاه درست نباشد، '
          'کد هم درست نیست.',
          style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
        ),
      ],
    );
  }

  Widget _plainRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: SadafSpace.s4,
      vertical: SadafSpace.s3,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: sadafText(SadafType.cap, FontWeight.w600, SadafColor.ink2),
        ),
        const SizedBox(height: 2),
        Text(value, style: sadafText(SadafType.body, FontWeight.w600)),
      ],
    ),
  );

  Widget _copyableRow(String label, String value, {required bool canCopy}) =>
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SadafSpace.s4,
          vertical: SadafSpace.s3,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: sadafText(
                      SadafType.cap,
                      FontWeight.w600,
                      SadafColor.ink2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      value,
                      style: sadafText(SadafType.body, FontWeight.w600),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
            if (canCopy)
              Tooltip(
                message: 'کپی $label',
                child: SadafIconButton(
                  icon: Icons.copy_outlined,
                  label: 'کپی $label',
                  onTap: () => _copy(value, label),
                ),
              ),
          ],
        ),
      );
}

/// Vault item editor (V04). Secret field obscured with eye,
/// strength meter, generator sheet (V05). Saving a
/// near-duplicate asks first (V07 sheet). Optional fields sit
/// behind «جزئیات بیشتر» like the prototype; nothing dropped.
class VaultEditorPage extends StatefulWidget {
  const VaultEditorPage({
    super.key,
    required this.service,
    this.item,
    this.initialKind = VaultKind.password,
    this.now,
  });

  final VaultService service;

  /// Injectable clock for the live-code preview in tests.
  final DateTime Function()? now;

  /// Existing row when editing; null when creating.
  final VaultItem? item;
  final VaultKind initialKind;

  @override
  State<VaultEditorPage> createState() => _VaultEditorPageState();
}

class _VaultEditorPageState extends State<VaultEditorPage>
    with WidgetsBindingObserver {
  late VaultKind _kind;
  late bool _favorite;
  late final TextEditingController _title;
  late final TextEditingController _username;
  late final TextEditingController _secret;
  late final TextEditingController _url;
  late final TextEditingController _notes;
  late final TextEditingController _link;
  late final TextEditingController _issuer;
  TotpAlgorithm _totpAlgorithm = TotpAlgorithm.sha1;
  int _totpDigits = 6;
  int _totpPeriod = 30;
  String? _linkError;
  bool _saving = false;
  bool _secretVisible = false;
  bool _detailsOpen = false;
  // Audit R-096 L-15: dirty snapshot for the discard guard.
  late final String _initialSnapshot;
  bool _saved = false;
  String _snapshot() => [
    _kind.name,
    _favorite,
    _title.text,
    _username.text,
    _secret.text,
    _url.text,
    _notes.text,
    _link.text,
    _issuer.text,
    _totpAlgorithm.name,
    _totpDigits,
    _totpPeriod,
  ].join('\u0000');
  bool get _dirty => _snapshot() != _initialSnapshot;
  void _edited() {
    if (mounted) setState(() {});
  }

  bool get _isNew => widget.item == null;

  Timer? _previewTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Screenshot/recents block here too (phase-7 audit): the
    // editor opens from the Home quick action while another
    // tab is selected, outside the shell's vault-tab hold.
    SecureWindow.acquire();
    // The live-code preview must tick (phase-7 audit).
    _previewTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _kind == VaultKind.totp) setState(() {});
    });
    final item = widget.item;
    _kind = item == null ? widget.initialKind : VaultKind.fromName(item.kind);
    _favorite = item?.favorite ?? false;
    _title = TextEditingController(text: item?.title ?? '');
    _username = TextEditingController(text: item?.username ?? '');
    _secret = TextEditingController(text: item?.secret ?? '');
    _url = TextEditingController(text: item?.url ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
    _link = TextEditingController();
    _issuer = TextEditingController(text: item?.totpIssuer ?? '');
    if (item != null) {
      _totpAlgorithm =
          TotpAlgorithm.fromName(item.totpAlgorithm) ?? TotpAlgorithm.sha1;
      _totpDigits = item.totpDigits == 8 ? 8 : 6;
      _totpPeriod = item.totpPeriod;
    }
    for (final c in [
      _title,
      _username,
      _secret,
      _url,
      _notes,
      _link,
      _issuer,
    ]) {
      c.addListener(_edited);
    }
    _initialSnapshot = _snapshot();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A revealed secret field hides on background (phase-7).
    if (state != AppLifecycleState.resumed && _secretVisible && mounted) {
      setState(() => _secretVisible = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SecureWindow.release();
    _previewTicker?.cancel();
    _title.dispose();
    _username.dispose();
    _secret.dispose();
    _url.dispose();
    _notes.dispose();
    _link.dispose();
    _issuer.dispose();
    super.dispose();
  }

  bool get _totpSecretValid =>
      _kind != VaultKind.totp || isValidTotpSecret(_secret.text);

  bool get _canSave =>
      _title.text.trim().isNotEmpty &&
      _title.text.trim().length <= VaultService.maxTitleChars &&
      _secret.text.isNotEmpty &&
      _secret.text.length <= VaultService.maxSecretChars &&
      _totpSecretValid &&
      !_saving;

  /// Fill the form from a pasted otpauth link (QR text). The
  /// error text never echoes the link or the seed.
  void _applyLink() {
    try {
      final config = parseOtpAuthUri(_link.text);
      setState(() {
        _linkError = null;
        _secret.text = config.secretBase32;
        _totpAlgorithm = config.algorithm;
        _totpDigits = config.digits;
        _totpPeriod = config.periodSeconds;
        if ((config.issuer ?? '').isNotEmpty) {
          _issuer.text = config.issuer!;
          if (_title.text.trim().isEmpty) _title.text = config.issuer!;
        }
        if ((config.account ?? '').isNotEmpty) {
          _username.text = config.account!;
        }
        _link.clear();
      });
    } on TotpFormatException catch (e) {
      setState(() => _linkError = totpErrorText(e.error));
    }
  }

  Future<void> _openGenerator() async {
    final generated = await showSadafSheet<String>(
      context,
      semanticLabel: 'ساختن رمز قوی',
      child: const PasswordGeneratorSheet(),
    );
    if (generated == null || !mounted) return;
    setState(() {
      _secret.text = generated;
      // Show what was generated so the owner can check it
      // before saving; the eye can hide it again.
      _secretVisible = true;
    });
  }

  Future<void> _save() async {
    // Duplicate check first: the loading spinner must not spin
    // behind the warning sheet.
    try {
      final duplicates = await widget.service.findDuplicates(
        kind: _kind,
        title: _title.text,
        username: _username.text,
        excludeId: widget.item?.id,
      );
      if (duplicates.isNotEmpty && mounted) {
        final ok = await showVaultConfirmSheet(
          context,
          title: 'مورد مشابهی هست',
          body:
              '«${duplicates.first.item.title}» با همین نام کاربری '
              'در گاوصندوق هست. باز هم ذخیره شود؟',
          actionLabel: 'باز هم ذخیره شود',
        );
        if (ok != true) return;
      }
      if (mounted) setState(() => _saving = true);
      if (_isNew) {
        await widget.service.create(
          kind: _kind,
          title: _title.text,
          username: _username.text,
          secret: _secret.text,
          url: _url.text,
          notes: _notes.text,
          favorite: _favorite,
          totpAlgorithm: _totpAlgorithm,
          totpDigits: _totpDigits,
          totpPeriod: _totpPeriod,
          totpIssuer: _issuer.text,
        );
      } else {
        await widget.service.update(
          widget.item!.id,
          kind: _kind,
          title: _title.text,
          username: _username.text,
          secret: _secret.text,
          url: _url.text,
          notes: _notes.text,
          favorite: _favorite,
          totpAlgorithm: _totpAlgorithm,
          totpDigits: _totpDigits,
          totpPeriod: _totpPeriod,
          totpIssuer: _issuer.text,
        );
      }
      if (mounted) {
        setState(() => _saved = true);
        await WidgetsBinding.instance.endOfFrame;
        if (mounted) Navigator.of(context).pop();
      }
    } catch (_) {
      // Never echo the secret in an error; just say it failed
      // and keep the form (phase-7 audit).
      if (mounted) {
        showSadafToast(context, message: 'ذخیره نشد؛ دوباره تلاش کن');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    String? hint,
    String? helper,
    String? error,
    bool obscure = false,
    bool ltr = false,
    bool autofocus = false,
    TextInputType? keyboardType,
    Widget? suffix,
    int minLines = 1,
    int maxLines = 1,
    ValueChanged<String>? onChanged,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
      ),
      const SizedBox(height: SadafSpace.s1),
      Semantics(
        label: label,
        textField: true,
        child: TextField(
          controller: controller,
          autofocus: autofocus,
          obscureText: obscure,
          keyboardType: keyboardType,
          minLines: minLines,
          maxLines: maxLines,
          // Vault fields do not teach the keyboard (phase-7).
          enableSuggestions: false,
          autocorrect: false,
          textDirection: ltr ? TextDirection.ltr : null,
          style: sadafText(SadafType.body, FontWeight.w500),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: sadafText(
              SadafType.body,
              FontWeight.w400,
              SadafColor.ink2,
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
              borderSide: BorderSide(
                color: error != null ? SadafColor.neg : SadafColor.fieldLine,
                width: error != null ? 2 : 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(SadafRadius.md),
              borderSide: BorderSide(
                color: error != null ? SadafColor.neg : SadafColor.accent,
                width: 2,
              ),
            ),
            suffixIcon: suffix,
          ),
          onChanged: onChanged,
        ),
      ),
      if (error != null) ...[
        const SizedBox(height: SadafSpace.s1),
        Text(
          error,
          style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.neg),
        ),
      ] else if (helper != null) ...[
        const SizedBox(height: SadafSpace.s1),
        Text(
          helper,
          style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
        ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final title = _isNew
        ? switch (_kind) {
            VaultKind.token => 'توکن جدید',
            VaultKind.totp => 'کد یک‌بارمصرف جدید',
            VaultKind.password => 'رمز عبور جدید',
          }
        : 'ویرایش مورد';
    return SadafDirtyGuard(
      dirty: _dirty,
      allowPop: _saved,
      child: SadafPage(
        title: title,
        children: [
          if (_kind == VaultKind.totp) ...[
            _field(
              label: 'پیوند otpauth (متن QR) را بچسبان',
              controller: _link,
              hint: 'otpauth://totp/…',
              helper: 'یا کلید مخفی را پایین دستی وارد کن.',
              error: _linkError,
              ltr: true,
              onChanged: (_) => setState(() => _linkError = null),
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'خواندن پیوند',
              kind: SadafButtonKind.secondary,
              onTap: _applyLink,
            ),
            const SizedBox(height: SadafSpace.s4),
          ],
          _field(
            label: _kind == VaultKind.password ? 'عنوان' : 'نام سرویس',
            controller: _title,
            autofocus: _isNew,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: SadafSpace.s4),
          if (_kind == VaultKind.password)
            _field(
              label: 'نام کاربری',
              controller: _username,
              ltr: true,
              onChanged: (_) => setState(() {}),
            )
          else if (_kind == VaultKind.token)
            _field(
              label: 'سرویس‌دهنده (اختیاری)',
              controller: _issuer,
              onChanged: (_) => setState(() {}),
            ),
          if (_kind != VaultKind.totp) const SizedBox(height: SadafSpace.s4),
          _field(
            label: _kind == VaultKind.totp ? 'کلید مخفی (Base32)' : _kind.label,
            controller: _secret,
            obscure: !_secretVisible,
            ltr: true,
            helper: _kind == VaultKind.totp
                ? 'حروف و عددهای کلیدی که سرویس داده است.'
                : null,
            error:
                _kind == VaultKind.totp &&
                    _secret.text.isNotEmpty &&
                    !_totpSecretValid
                ? 'کلید مخفی معتبر نیست؛ حروف و عددهای آن را بررسی کن.'
                : null,
            suffix: IconButton(
              tooltip: _secretVisible ? 'پنهان کردن' : 'نمایش',
              icon: Icon(
                _secretVisible
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
              ),
              onPressed: () => setState(() => _secretVisible = !_secretVisible),
            ),
            onChanged: (_) => setState(() {}),
          ),
          if (_kind != VaultKind.totp) ...[
            const SizedBox(height: SadafSpace.s2),
            PasswordStrengthMeter(
              strength: estimatePasswordStrength(_secret.text),
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'ساختن رمز قوی',
              kind: SadafButtonKind.secondary,
              icon: Icons.refresh_outlined,
              onTap: _openGenerator,
            ),
          ],
          if (_kind == VaultKind.totp) ...[
            if (_totpSecretValid && _secret.text.isNotEmpty) ...[
              const SizedBox(height: SadafSpace.s4),
              Row(
                children: [
                  Text(
                    'کد فعلی: ',
                    style: sadafText(SadafType.body, FontWeight.w600),
                  ),
                  Expanded(
                    child: TotpCodeView(
                      config: TotpConfig(
                        secretBase32: normalizeBase32(_secret.text),
                        algorithm: _totpAlgorithm,
                        digits: _totpDigits,
                        periodSeconds: _totpPeriod,
                      ),
                      now: widget.now?.call() ?? DateTime.now(),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: SadafSpace.s4),
            SadafList(
              children: [
                _choiceRow(
                  'رقم',
                  '${toPersianDigits('$_totpDigits')} رقمی',
                  () => _choiceSheet<int>(
                    title: 'رقم',
                    options: const [6, 8],
                    labelOf: (d) => '${toPersianDigits('$d')} رقمی',
                    onPick: (d) => setState(() => _totpDigits = d),
                  ),
                ),
                _choiceRow(
                  'دوره',
                  '${toPersianDigits('$_totpPeriod')} ثانیه',
                  () => _choiceSheet<int>(
                    title: 'دوره',
                    options: const [15, 30, 60],
                    labelOf: (p) => '${toPersianDigits('$p')} ثانیه',
                    onPick: (p) => setState(() => _totpPeriod = p),
                  ),
                ),
              ],
            ),
            const SizedBox(height: SadafSpace.s2),
            Text(
              'کد با ساعت دستگاه ساخته می‌شود؛ اگر ساعت دستگاه '
              'درست نباشد، کد هم درست نیست.',
              style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
            ),
          ],
          const SizedBox(height: SadafSpace.s4),
          SadafTapTarget(
            semanticLabel: 'جزئیات بیشتر',
            expanded: _detailsOpen,
            onTap: () => setState(() => _detailsOpen = !_detailsOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: SadafSpace.s2),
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
                  const SizedBox(width: SadafSpace.s1),
                  AnimatedRotation(
                    turns: _detailsOpen ? 0.5 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : SadafMotionToken.mid,
                    child: const Icon(
                      Icons.keyboard_arrow_down,
                      size: 20,
                      color: SadafColor.accentText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_detailsOpen) ...[
            const SizedBox(height: SadafSpace.s3),
            Text(
              'نوع',
              style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
            ),
            const SizedBox(height: SadafSpace.s2),
            SadafSegmented(
              labels: [for (final k in VaultKind.values) k.label],
              selectedIndex: _kind.index,
              onSelected: (i) => setState(() => _kind = VaultKind.values[i]),
            ),
            if (_kind != VaultKind.password) ...[
              const SizedBox(height: SadafSpace.s4),
              _field(label: 'نام کاربری', controller: _username, ltr: true),
            ],
            if (_kind == VaultKind.totp) ...[
              const SizedBox(height: SadafSpace.s4),
              _field(label: 'سرویس‌دهنده (اختیاری)', controller: _issuer),
              const SizedBox(height: SadafSpace.s3),
              Wrap(
                spacing: SadafSpace.s2,
                runSpacing: SadafSpace.s2,
                children: [
                  for (final algorithm in TotpAlgorithm.values)
                    SadafChip(
                      label: algorithm.label,
                      selected: _totpAlgorithm == algorithm,
                      onTap: () => setState(() => _totpAlgorithm = algorithm),
                    ),
                ],
              ),
            ],
            const SizedBox(height: SadafSpace.s4),
            _field(
              label: 'نشانی (اختیاری)',
              controller: _url,
              ltr: true,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: SadafSpace.s4),
            _field(
              label: 'یادداشت (اختیاری)',
              controller: _notes,
              minLines: 2,
              maxLines: 4,
            ),
            const SizedBox(height: SadafSpace.s3),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'علاقه‌مندی',
                    style: sadafText(SadafType.body, FontWeight.w600),
                  ),
                ),
                SadafSwitch(
                  value: _favorite,
                  label: 'علاقه‌مندی',
                  onChanged: (v) => setState(() => _favorite = v),
                ),
              ],
            ),
          ],
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: 'ذخیره',
            loading: _saving,
            onTap: _canSave ? _save : null,
          ),
        ],
      ),
    );
  }

  Widget _choiceRow(String label, String value, VoidCallback onTap) =>
      SadafRow(title: label, caption: value, showChevron: true, onTap: onTap);

  Future<void> _choiceSheet<T>({
    required String title,
    required List<T> options,
    required String Function(T) labelOf,
    required ValueChanged<T> onPick,
  }) async {
    final picked = await showSadafSheet<T>(
      context,
      semanticLabel: title,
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
              Text(title, style: sadafText(SadafType.title, FontWeight.w800)),
              const SizedBox(height: SadafSpace.s3),
              SadafList(
                children: [
                  for (final option in options)
                    SadafRow(
                      title: labelOf(option),
                      showChevron: true,
                      onTap: () => Navigator.of(sheetContext).pop(option),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) onPick(picked);
  }
}

/// Strength bar + Persian label (step 7.2). Computed locally;
/// nothing about the password leaves the app.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.strength});

  final PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    final color = switch (strength.score) {
      0 || 1 => SadafColor.neg,
      2 => SadafColor.warn,
      _ => SadafColor.pos,
    };
    return Semantics(
      label: 'قدرت رمز: ${strength.label}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(SadafRadius.pill),
              child: LinearProgressIndicator(
                value: strength.fraction,
                minHeight: 6,
                color: color,
                backgroundColor: SadafColor.track,
              ),
            ),
            const SizedBox(height: SadafSpace.s1),
            Row(
              children: [
                Text(
                  'قدرت رمز: ',
                  style: sadafText(
                    SadafType.cap,
                    FontWeight.w500,
                    SadafColor.ink2,
                  ),
                ),
                Text(
                  strength.label,
                  style: sadafText(SadafType.cap, FontWeight.w700, color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Generator sheet (V05, step 7.2): length and character
/// classes, regenerate, strength, then use it. Pops with the
/// chosen password or null. Logic in password_tools.dart.
class PasswordGeneratorSheet extends StatefulWidget {
  const PasswordGeneratorSheet({super.key});

  @override
  State<PasswordGeneratorSheet> createState() => _PasswordGeneratorSheetState();
}

class _PasswordGeneratorSheetState extends State<PasswordGeneratorSheet>
    with WidgetsBindingObserver {
  PasswordGeneratorOptions _options = const PasswordGeneratorOptions();
  late String _candidate = generatePassword(_options);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The unsaved candidate does not sit on screen across a
    // backgrounding (phase-7 audit); a fresh one is generated.
    // Only real backgrounding (paused/hidden) regenerates.
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        mounted) {
      _regenerate();
    }
  }

  void _regenerate([PasswordGeneratorOptions? options]) {
    setState(() {
      if (options != null) _options = options;
      _candidate = generatePassword(_options);
    });
  }

  void _toggle(
    bool Function(PasswordGeneratorOptions) read,
    PasswordGeneratorOptions Function(bool value) write,
    bool value,
  ) {
    final next = write(value);
    // At least one character class must stay on.
    if (next.classCount == 0) return;
    _regenerate(next);
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged) =>
      Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SadafSpace.s4,
          vertical: SadafSpace.s1,
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: sadafText(SadafType.body, FontWeight.w600),
              ),
            ),
            SadafSwitch(value: value, label: label, onChanged: onChanged),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        SadafSpace.s4,
        0,
        SadafSpace.s4,
        SadafSpace.s5,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'ساختن رمز قوی',
              style: sadafText(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s2),
            Text(
              'رمز پیشنهادی:',
              style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
            ),
            const SizedBox(height: SadafSpace.s2),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: SadafSpace.s4,
                vertical: SadafSpace.s3,
              ),
              decoration: BoxDecoration(
                color: SadafColor.surface,
                borderRadius: BorderRadius.circular(SadafRadius.lg),
                border: Border.all(color: SadafColor.edge),
                boxShadow: const [SadafShadow.surface],
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                // Plain Text (phase-7 audit): selection copy
                // bypassed clipboard auto-clear.
                child: Semantics(
                  liveRegion: true,
                  label: 'رمز پیشنهادی: $_candidate',
                  child: ExcludeSemantics(
                    child: Text(
                      _candidate,
                      style: sadafText(SadafType.title, FontWeight.w700),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: SadafSpace.s3),
            PasswordStrengthMeter(
              strength: estimatePasswordStrength(_candidate),
            ),
            const SizedBox(height: SadafSpace.s3),
            Row(
              children: [
                Text(
                  'طول رمز: ',
                  style: sadafText(SadafType.body, FontWeight.w600),
                ),
                Text(
                  toPersianDigits('${_options.length}'),
                  style: sadafText(SadafType.body, FontWeight.w700),
                ),
              ],
            ),
            Semantics(
              label: 'طول رمز',
              child: Slider(
                value: _options.length.toDouble(),
                min: 8,
                max: 32,
                divisions: 24,
                label: toPersianDigits('${_options.length}'),
                onChanged: (v) =>
                    _regenerate(_options.copyWith(length: v.round())),
              ),
            ),
            SadafList(
              children: [
                _switchRow(
                  'حروف کوچک',
                  _options.lowercase,
                  (v) => _toggle(
                    (o) => o.lowercase,
                    (v) => _options.copyWith(lowercase: v),
                    v,
                  ),
                ),
                _switchRow(
                  'حروف بزرگ',
                  _options.uppercase,
                  (v) => _toggle(
                    (o) => o.uppercase,
                    (v) => _options.copyWith(uppercase: v),
                    v,
                  ),
                ),
                _switchRow(
                  'عدد',
                  _options.digits,
                  (v) => _toggle(
                    (o) => o.digits,
                    (v) => _options.copyWith(digits: v),
                    v,
                  ),
                ),
                _switchRow(
                  'نشانه',
                  _options.symbols,
                  (v) => _toggle(
                    (o) => o.symbols,
                    (v) => _options.copyWith(symbols: v),
                    v,
                  ),
                ),
                _switchRow(
                  'بدون نویسه‌های شبیه هم',
                  _options.excludeAmbiguous,
                  (v) => _regenerate(_options.copyWith(excludeAmbiguous: v)),
                ),
              ],
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafButton(
              label: 'یکی دیگر بساز',
              kind: SadafButtonKind.secondary,
              onTap: () => _regenerate(),
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafButton(
              label: 'استفاده از این رمز',
              onTap: () => Navigator.of(context).pop(_candidate),
            ),
          ],
        ),
      ),
    );
  }
}

/// Persian text for a rejected seed/link; never echoes it.
String totpErrorText(TotpParseError error) => switch (error) {
  TotpParseError.emptySecret => 'کلید مخفی خالی است.',
  TotpParseError.invalidBase32 =>
    'کلید مخفی معتبر نیست؛ حروف و عددهای آن را بررسی کن.',
  TotpParseError.secretTooShort => 'کلید مخفی خیلی کوتاه است.',
  TotpParseError.notOtpAuthLink => 'این پیوند otpauth نیست.',
  TotpParseError.hotpNotSupported =>
    'کد شمارشی (HOTP) پشتیبانی نمی‌شود؛ فقط کد زمانی.',
  TotpParseError.missingSecret => 'در پیوند کلید مخفی نیست.',
  TotpParseError.unsupportedAlgorithm =>
    'روش ساخت کد در پیوند پشتیبانی نمی‌شود.',
  TotpParseError.unsupportedDigits => 'فقط کد ۶ یا ۸ رقمی پشتیبانی می‌شود.',
  TotpParseError.invalidPeriod => 'دوره زمانی کد در پیوند معتبر نیست.',
};
