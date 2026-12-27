/// Reminders (N06-N08), Sadaf Phase 2 Stage 6 (R-092).
///
/// Grouped overdue / today / upcoming / done by Tehran calendar
/// day, swipe right = done, swipe left = snooze one hour, menu
/// sheet for done / snooze 1h / snooze 3h / cash paid / edit /
/// delete. Notification permission is explained and requested
/// here, never on cold start; on Windows (no background
/// scheduler yet) the banner says reminders are in-app only
/// instead of pretending. Logic lives in reminders.dart and is
/// untouched; this file is only the Sadaf UI layer.
///
/// [RemindersPage.embedded] renders just the content (no header,
/// no add button) for the Notebook یادآوری‌ها segment; the
/// standalone page keeps its own header and add button.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/jalali_picker_sheet.dart';
import '../../design/motion.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import 'reminders.dart';

class RemindersPage extends StatefulWidget {
  const RemindersPage({
    super.key,
    this.database,
    this.scheduler,
    this.clock,
    this.embedded = false,
  });

  final LocketDatabase? database;
  final ReminderScheduler? scheduler;
  final DateTime Function()? clock;

  /// True inside the Notebook segment: no own header or add
  /// button (the Notebook header and segment add button own
  /// those). Standalone (More / search / notifications) keeps
  /// both.
  final bool embedded;

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

IconData reminderKindIcon(ReminderKind kind) => switch (kind) {
  ReminderKind.birthday => Icons.cake_outlined,
  ReminderKind.appointment => Icons.event_outlined,
  ReminderKind.anniversary => Icons.favorite_outline,
  ReminderKind.memorial => Icons.local_florist_outlined,
  ReminderKind.bill => Icons.receipt_long_outlined,
  ReminderKind.rent => Icons.home_outlined,
  ReminderKind.expiry => Icons.badge_outlined,
  ReminderKind.subscription => Icons.autorenew_outlined,
  ReminderKind.medication => Icons.medication_outlined,
  ReminderKind.carService => Icons.directions_car_outlined,
  ReminderKind.travel => Icons.flight_outlined,
  ReminderKind.followUp => Icons.call_outlined,
  ReminderKind.custom => Icons.alarm_outlined,
};

/// Add button with the add-morph (MOTION.md #8): the circle
/// springs open (morph spring, plus rotates toward a cross)
/// while its sheet/editor opens, then settles back. Reduced
/// motion opens instantly with no morph. Shared by the Notebook
/// segment add button and the standalone reminders page.
class MorphAddButton extends StatefulWidget {
  const MorphAddButton({super.key, required this.label, required this.onTap});

  final String label;

  /// Runs the add flow; the morph stays open until it completes.
  final Future<void> Function()? onTap;

  @override
  State<MorphAddButton> createState() => _MorphAddButtonState();
}

class _MorphAddButtonState extends State<MorphAddButton>
    with SingleTickerProviderStateMixin {
  late final SadafSpringValue _morph = SadafSpringValue(
    vsync: this,
    initial: 0,
    spring: SadafSpring.morph,
  );

  @override
  void dispose() {
    _morph.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    final action = widget.onTap;
    if (action == null) return;
    SadafHaptic.tap();
    _morph.reduceMotion = sadafReduceMotion(context);
    _morph.animateTo(1);
    try {
      await action();
    } finally {
      if (mounted) _morph.animateTo(0);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _morph,
    builder: (context, child) {
      final t = _morph.value.clamp(0.0, 1.0);
      return Transform.rotate(
        angle: t * 0.7853981633974483, // plus -> cross
        child: Transform.scale(scale: 1 + 0.12 * t, child: child),
      );
    },
    child: SadafAddButton(
      label: widget.label,
      onTap: widget.onTap == null ? null : _tap,
    ),
  );
}

class _RemindersPageState extends State<RemindersPage> {
  Map<ReminderGroup, List<ReminderEntry>> _groups = const {};
  bool _loading = true;
  bool? _hasPermission;
  bool? _canExact;

  RemindersService? get _service => widget.database == null
      ? null
      : RemindersService(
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
  void didUpdateWidget(RemindersPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.database != widget.database) _reload();
  }

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final groups = await service.grouped();
    final scheduler = service.scheduler;
    final permission = scheduler.isSupported
        ? await scheduler.hasPermission()
        : null;
    final exact = scheduler.isSupported && permission == true
        ? await scheduler.canScheduleExact()
        : null;
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _hasPermission = permission;
      _canExact = exact;
      _loading = false;
    });
  }

  void _toast(String message) => showSadafToast(context, message: message);

  Future<void> _openEditor(ReminderEntry? entry) async {
    final service = _service;
    if (service == null) return;
    final saved = await Navigator.of(context).push<bool>(
      SadafPageRoute<bool>(
        builder: (_) => ReminderEditorPage(
          service: service,
          entry: entry,
          clock: widget.clock,
        ),
      ),
    );
    if (saved == true) await _reload();
  }

  static const _groupTitles = <ReminderGroup, String>{
    ReminderGroup.overdue: 'عقب‌افتاده',
    ReminderGroup.today: 'امروز',
    ReminderGroup.upcoming: 'پیش‌رو',
    ReminderGroup.done: 'انجام‌شده',
  };

  @override
  Widget build(BuildContext context) {
    final content = ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _body(hidden),
      ),
    );
    if (widget.embedded) return content;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return Stack(
      children: [
        SadafPage(
          title: 'یادآوری‌ها',
          bottomPadding: wide ? 40 : 96,
          children: [content],
        ),
        Positioned(
          left: 20,
          bottom: wide ? 24 : 100,
          child: MorphAddButton(
            label: 'یادآوری جدید',
            onTap: _service == null ? null : () => _openEditor(null),
          ),
        ),
      ],
    );
  }

  List<Widget> _body(bool hidden) {
    final service = _service;
    final isEmpty = _groups.values.every((g) => g.isEmpty);
    return [
      if (service != null) ..._permissionBanner(service),
      if (_loading)
        const SadafSkeleton(bars: 3)
      else if (isEmpty)
        const SadafEmptyState(
          icon: Icons.alarm_outlined,
          message:
              'هنوز یادآوری نداری. تولد، قرار، قبض، دارو و هر '
              'چیز دیگری را با دکمه زیر اضافه کن.',
        )
      else ...[
        for (final group in ReminderGroup.values)
          if ((_groups[group] ?? const []).isNotEmpty) ...[
            SadafSectionTitle(_groupTitles[group]!),
            SadafList(
              children: [
                for (final entry in _groups[group]!)
                  _reminderRow(entry, group, hidden),
              ],
            ),
          ],
        const SizedBox(height: SadafSpace.s4),
        Text(
          'راست: انجام شد · چپ: تعویق یک ساعت',
          textAlign: TextAlign.center,
          style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
        ),
      ],
    ];
  }

  List<Widget> _permissionBanner(RemindersService service) {
    final scheduler = service.scheduler;
    if (!scheduler.isSupported) {
      return const [
        SadafBanner(
          text:
              'در ویندوز یادآوری فعلاً فقط داخل برنامه دیده می‌شود '
              'و اعلان پس‌زمینه ندارد. روی گوشی اندرویدی اعلان '
              'سر وقت می‌آید.',
        ),
        SizedBox(height: SadafSpace.s4),
      ];
    }
    if (_hasPermission == false) {
      return [
        const SadafBanner(
          icon: Icons.notifications_off_outlined,
          tone: SadafTone.warn,
          text:
              'برای اینکه یادآوری‌ها سر وقت روی گوشی اعلان شوند، '
              'اجازه اعلان لازم است.',
        ),
        const SizedBox(height: SadafSpace.s3),
        SadafButton(
          label: 'اجازه اعلان',
          onTap: () async {
            await scheduler.requestPermission();
            await service.resync();
            await _reload();
          },
        ),
        const SizedBox(height: SadafSpace.s4),
      ];
    }
    if (_canExact == false) {
      return [
        const SadafBanner(
          icon: Icons.schedule_outlined,
          tone: SadafTone.warn,
          text:
              'اندروید برای اعلان دقیق سر ساعت، اجازه جداگانه '
              'می‌خواهد. بدون آن یادآوری ممکن است چند دقیقه '
              'دیرتر برسد.',
        ),
        const SizedBox(height: SadafSpace.s3),
        SadafButton(
          label: 'باز کردن تنظیمات اجازه دقیق',
          kind: SadafButtonKind.secondary,
          onTap: () => scheduler.openExactAlarmSettings(),
        ),
        const SizedBox(height: SadafSpace.s4),
      ];
    }
    return const [];
  }

  Future<void> _done(ReminderEntry entry) async {
    await _service!.markDone(entry.reminder.id);
    if (mounted) showSadafSuccess(context, label: 'انجام شد');
    await _reload();
  }

  Future<void> _snooze(ReminderEntry entry, Duration by, String message) async {
    await _service!.snooze(entry.reminder.id, by);
    if (mounted) _toast(message);
    await _reload();
  }

  /// N07 menu sheet: done, snooze 1h/3h, cash paid (only when
  /// the reminder carries an amount), edit, delete.
  Future<void> _menu(ReminderEntry entry) async {
    final service = _service!;
    final action = await showSadafSheet<String>(
      context,
      semanticLabel: 'گزینه‌های یادآوری',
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
                'گزینه‌های یادآوری',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s3),
              SadafList(
                children: [
                  SadafRow(
                    title: 'انجام شد',
                    icon: Icons.check,
                    tone: SadafTone.pos,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop('done'),
                  ),
                  SadafRow(
                    title: 'تعویق یک ساعت',
                    icon: Icons.schedule_outlined,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop('snooze1h'),
                  ),
                  SadafRow(
                    title: 'تعویق سه ساعت',
                    icon: Icons.schedule_outlined,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop('snooze3h'),
                  ),
                  if (entry.reminder.amountToman != null)
                    SadafRow(
                      title: 'نقدی پرداخت شد',
                      icon: Icons.payments_outlined,
                      showChevron: true,
                      onTap: () => Navigator.of(sheetContext).pop('cash'),
                    ),
                  SadafRow(
                    title: 'ویرایش',
                    icon: Icons.edit_outlined,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop('edit'),
                  ),
                  SadafRow(
                    title: 'حذف',
                    icon: Icons.delete_outline,
                    tone: SadafTone.neg,
                    showChevron: true,
                    onTap: () => Navigator.of(sheetContext).pop('delete'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'done':
        await _done(entry);
      case 'snooze1h':
        await _snooze(entry, const Duration(hours: 1), 'یک ساعت تعویق افتاد');
      case 'snooze3h':
        await _snooze(entry, const Duration(hours: 3), 'سه ساعت تعویق افتاد');
      case 'cash':
        await service.settleCash(entry.reminder.id);
        if (mounted) {
          showSadafSuccess(
            context,
            label: 'نقدی پرداخت شد',
            kind: SadafSuccessKind.coin,
          );
        }
        await _reload();
      case 'edit':
        await _openEditor(entry);
      case 'delete':
        await service.delete(entry.reminder.id);
        if (mounted) _toast('یادآوری حذف شد');
        await _reload();
    }
  }

  Widget _reminderRow(ReminderEntry entry, ReminderGroup group, bool hidden) {
    final done = group == ReminderGroup.done;
    final caption = [
      hidden ? entry.subtitleWithoutAmount : entry.subtitle,
      if (entry.reminder.snoozedUntil != null && !done)
        'تعویق تا ${reminderDueLabel(entry.reminder.snoozedUntil!)}',
    ].join(' · ');
    final row = _ReminderRowContent(
      entry: entry,
      caption: caption,
      done: done,
      overdue: group == ReminderGroup.overdue,
      onTap: () => _openEditor(entry),
      trailing: done
          ? SadafIconButton(
              icon: Icons.undo_outlined,
              label: 'برگرداندن',
              onTap: () async {
                await _service!.reopen(entry.reminder.id);
                await _reload();
              },
            )
          : SadafIconButton(
              icon: Icons.more_vert,
              label: 'گزینه‌های یادآوری',
              onTap: () => _menu(entry),
            ),
    );
    if (done) return row;
    return SadafSwipeRow(
      onDone: () => _done(entry),
      onSnooze: () =>
          _snooze(entry, const Duration(hours: 1), 'یک ساعت تعویق افتاد'),
      child: row,
    );
  }
}

class _ReminderRowContent extends StatelessWidget {
  const _ReminderRowContent({
    required this.entry,
    required this.caption,
    required this.done,
    required this.overdue,
    required this.onTap,
    required this.trailing,
  });

  final ReminderEntry entry;
  final String caption;
  final bool done;
  final bool overdue;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = overdue
        ? (SadafColor.negSoft, SadafColor.neg)
        : (SadafColor.accentSoft, SadafColor.accentText);
    return Semantics(
      button: true,
      label: '${entry.reminder.title}، $caption',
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
                  color: bg,
                  borderRadius: BorderRadius.circular(SadafRadius.md),
                ),
                child: Icon(
                  reminderKindIcon(entry.kind),
                  size: SadafSize.icon,
                  color: fg,
                ),
              ),
              const SizedBox(width: SadafSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      entry.reminder.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          sadafText(
                            SadafType.body,
                            FontWeight.w700,
                            done ? SadafColor.ink2 : SadafColor.ink,
                          ).copyWith(
                            decoration: done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                    ),
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sadafText(
                        SadafType.cap,
                        FontWeight.w400,
                        SadafColor.ink2,
                      ),
                    ),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Create/edit one reminder (N08): kind, title, Jalali date +
/// Tehran time first; person, birth year, amount, repeat,
/// advance notice and note behind «جزئیات بیشتر» (open from the
/// start when editing). Validation is inline under the field.
class ReminderEditorPage extends StatefulWidget {
  const ReminderEditorPage({
    super.key,
    required this.service,
    this.entry,
    this.clock,
  });

  final RemindersService service;
  final ReminderEntry? entry;
  final DateTime Function()? clock;

  @override
  State<ReminderEditorPage> createState() => _ReminderEditorPageState();
}

class _ReminderEditorPageState extends State<ReminderEditorPage> {
  late ReminderKind _kind;
  late final TextEditingController _title;
  late final TextEditingController _person;
  late final TextEditingController _note;
  late final TextEditingController _amount;
  late final TextEditingController _birthYear;
  late int _year;
  late int _month;
  late int _day;
  late int _hour;
  late int _minute;
  late ReminderRepeat _repeat;
  late int _advanceMinutes;
  bool _saving = false;
  late bool _expanded;
  String? _titleError;
  String? _amountError;
  String? _birthYearError;
  // Audit R-096 L-15: dirty snapshot for the discard guard.
  late final String _initialSnapshot;
  bool _saved = false;
  String _snapshot() => [
    _kind.name,
    _title.text,
    _person.text,
    _note.text,
    _amount.text,
    _birthYear.text,
    _year,
    _month,
    _day,
    _hour,
    _minute,
    _repeat.name,
    _advanceMinutes,
  ].join('\u0000');
  bool get _dirty => _snapshot() != _initialSnapshot;
  void _edited() {
    if (mounted) setState(() {});
  }

  bool get _isNew => widget.entry == null;

  @override
  void initState() {
    super.initState();
    final r = widget.entry?.reminder;
    final now = (widget.clock?.call() ?? DateTime.now().toUtc()).add(
      tehranOffset,
    );
    final tomorrow = jalaliFromGregorian(now.add(const Duration(days: 1)));
    _kind = r == null
        ? ReminderKind.appointment
        : ReminderKind.fromName(r.kind);
    _title = TextEditingController(text: r?.title ?? '');
    _person = TextEditingController(text: r?.personName ?? '');
    _note = TextEditingController(text: r?.note ?? '');
    _amount = TextEditingController(
      text: r?.amountToman == null ? '' : '${r!.amountToman}',
    );
    _birthYear = TextEditingController(
      text: r?.birthYear == null ? '' : '${r!.birthYear}',
    );
    _year = r?.dueYear ?? tomorrow.year;
    _month = r?.dueMonth ?? tomorrow.month;
    _day = r?.dueDay ?? tomorrow.day;
    _hour = r?.dueHour ?? 9;
    _minute = r?.dueMinute ?? 0;
    _repeat = r == null
        ? _kind.defaultRepeat
        : ReminderRepeat.fromName(r.repeat);
    _advanceMinutes = r?.advanceMinutes ?? _kind.defaultAdvanceMinutes;
    _expanded = !_isNew;
    for (final c in [_title, _person, _note, _amount, _birthYear]) {
      c.addListener(_edited);
    }
    _initialSnapshot = _snapshot();
  }

  @override
  void dispose() {
    _title.dispose();
    _person.dispose();
    _note.dispose();
    _amount.dispose();
    _birthYear.dispose();
    super.dispose();
  }

  static int? _parseNumber(String text) {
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

  Future<void> _save() async {
    final titleError = _title.text.trim().isEmpty
        ? 'عنوان یادآوری را بنویس'
        : null;
    final amountError =
        _kind.wantsAmount &&
            _amount.text.trim().isNotEmpty &&
            _parseNumber(_amount.text) == null
        ? 'مبلغ به تومان را درست وارد کن'
        : null;
    final birthYearError =
        _kind == ReminderKind.birthday &&
            _birthYear.text.trim().isNotEmpty &&
            _parseNumber(_birthYear.text) == null
        ? 'سال تولد را درست وارد کن'
        : null;
    if (titleError != null || amountError != null || birthYearError != null) {
      setState(() {
        _titleError = titleError;
        _amountError = amountError;
        _birthYearError = birthYearError;
        if (amountError != null || birthYearError != null) _expanded = true;
      });
      return;
    }
    setState(() {
      _titleError = null;
      _amountError = null;
      _birthYearError = null;
      _saving = true;
    });
    final draft = ReminderDraft(
      kind: _kind,
      title: _title.text,
      personName: _person.text,
      note: _note.text,
      dueYear: _year,
      dueMonth: _month,
      dueDay: _day,
      dueHour: _hour,
      dueMinute: _minute,
      repeat: _repeat,
      advanceMinutes: _advanceMinutes,
      amountToman: _kind.wantsAmount ? _parseNumber(_amount.text) : null,
      birthYear: _kind == ReminderKind.birthday
          ? _parseNumber(_birthYear.text)
          : null,
    );
    if (_isNew) {
      await widget.service.create(draft);
    } else {
      await widget.service.update(widget.entry!.reminder.id, draft);
    }
    if (mounted) {
      showSadafSuccess(context, label: 'ذخیره شد');
      setState(() => _saved = true);
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showJalaliPickerSheet(
      context,
      initial: JalaliDate(_year, _month, _day),
    );
    if (picked != null && mounted) {
      setState(() {
        _year = picked.year;
        _month = picked.month;
        _day = picked.day;
      });
    }
  }

  Future<void> _pickTime() async {
    var hour = _hour;
    var minute = _minute;
    final picked = await showSadafSheet<(int, int)>(
      context,
      semanticLabel: 'ساعت',
      child: StatefulBuilder(
        builder: (context, setSheetState) => Padding(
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
              Text('ساعت', style: sadafText(SadafType.title, FontWeight.w800)),
              const SizedBox(height: SadafSpace.s4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _stepper(
                    label: 'ساعت',
                    value: hour,
                    minValue: 0,
                    maxValue: 23,
                    onChanged: (v) => setSheetState(() => hour = v),
                  ),
                  _stepper(
                    label: 'دقیقه',
                    value: minute,
                    minValue: 0,
                    maxValue: 55,
                    step: 5,
                    onChanged: (v) => setSheetState(() => minute = v),
                  ),
                ],
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'تأیید ساعت',
                onTap: () => Navigator.of(context).pop((hour, minute)),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _hour = picked.$1;
        _minute = picked.$2;
      });
    }
  }

  Widget _stepper({
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
    required int minValue,
    required int maxValue,
    int step = 1,
  }) => Column(
    children: [
      Text(
        label,
        style: sadafText(SadafType.sm, FontWeight.w600, SadafColor.ink2),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SadafIconButton(
            icon: Icons.remove_circle_outline,
            label: 'کمتر',
            onTap: () =>
                onChanged(value - step < minValue ? maxValue : value - step),
          ),
          SizedBox(
            width: 52,
            child: Text(
              toPersianDigits(value.toString().padLeft(2, '0')),
              textAlign: TextAlign.center,
              style: sadafText(SadafType.num, FontWeight.w800),
            ),
          ),
          SadafIconButton(
            icon: Icons.add_circle_outline,
            label: 'بیشتر',
            onTap: () =>
                onChanged(value + step > maxValue ? minValue : value + step),
          ),
        ],
      ),
    ],
  );

  /// Generic choice sheet (kind / repeat / advance): rows with
  /// a check on the current value.
  Future<T?> _pickChoice<T>({
    required String title,
    required List<(T, String, IconData?)> choices,
    required T current,
  }) => showSadafSheet<T>(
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
                for (final (value, label, icon) in choices)
                  SadafRow(
                    title: label,
                    icon: icon,
                    trailing: value == current
                        ? const Icon(
                            Icons.check,
                            size: 20,
                            color: SadafColor.accentText,
                          )
                        : null,
                    showChevron: value != current,
                    onTap: () => Navigator.of(sheetContext).pop(value),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _pickKind() async {
    final kind = await _pickChoice<ReminderKind>(
      title: 'نوع یادآوری',
      current: _kind,
      choices: [
        for (final k in ReminderKind.values) (k, k.label, reminderKindIcon(k)),
      ],
    );
    if (kind != null && mounted) {
      setState(() {
        _kind = kind;
        if (_isNew) {
          _repeat = kind.defaultRepeat;
          _advanceMinutes = kind.defaultAdvanceMinutes;
        }
      });
    }
  }

  Future<void> _pickRepeat() async {
    final repeat = await _pickChoice<ReminderRepeat>(
      title: 'تکرار',
      current: _repeat,
      choices: [for (final r in ReminderRepeat.values) (r, r.label, null)],
    );
    if (repeat != null && mounted) setState(() => _repeat = repeat);
  }

  Future<void> _pickAdvance() async {
    final minutes = await _pickChoice<int>(
      title: 'اعلان زودتر',
      current: _advanceMinutes,
      choices: [
        for (final (m, label) in reminderAdvanceChoices) (m, label, null),
      ],
    );
    if (minutes != null && mounted) {
      setState(() => _advanceMinutes = minutes);
    }
  }

  String get _advanceLabel => reminderAdvanceChoices
      .firstWhere(
        (c) => c.$1 == _advanceMinutes,
        orElse: () => (_advanceMinutes, 'سر وقت'),
      )
      .$2;

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        '\u200f${toPersianDigits('$_day')} '
        '${JalaliDate.monthNames[_month - 1]} '
        '${toPersianDigits('$_year')}';
    final timeLabel =
        '${toPersianDigits(_hour.toString().padLeft(2, '0'))}:'
        '${toPersianDigits(_minute.toString().padLeft(2, '0'))}';
    return SadafDirtyGuard(
      dirty: _dirty,
      allowPop: _saved,
      child: SadafPage(
        title: _isNew ? 'یادآوری جدید' : 'ویرایش یادآوری',
        children: [
          SadafList(
            children: [
              SadafRow(
                title: 'نوع یادآوری',
                caption: _kind.label,
                icon: reminderKindIcon(_kind),
                showChevron: true,
                onTap: _pickKind,
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafField(
            label: 'عنوان یادآوری',
            controller: _title,
            error: _titleError,
            onChanged: (_) {
              if (_titleError != null) setState(() => _titleError = null);
            },
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafList(
            children: [
              SadafRow(
                title: 'تاریخ',
                caption: dateLabel,
                icon: Icons.calendar_month_outlined,
                showChevron: true,
                onTap: _pickDate,
              ),
              SadafRow(
                title: 'ساعت',
                caption: timeLabel,
                icon: Icons.schedule_outlined,
                showChevron: true,
                onTap: _pickTime,
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s3),
          SadafTapTarget(
            expanded: _expanded,
            semanticLabel: 'جزئیات بیشتر',
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: SadafSpace.s3),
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
                    turns: _expanded ? 0.5 : 0,
                    duration: sadafDuration(context, SadafMotionToken.mid),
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
          if (_expanded) ..._details(),
          const SizedBox(height: SadafSpace.s3),
          Text(
            'تاریخ‌ها شمسی و ساعت‌ها به وقت تهران‌اند.',
            style: sadafText(SadafType.cap, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: 'ذخیره',
            loading: _saving,
            onTap: _saving ? null : _save,
          ),
          if (!_isNew) ...[
            const SizedBox(height: SadafSpace.s2),
            SadafButton(
              label: 'حذف یادآوری',
              kind: SadafButtonKind.text,
              onTap: () async {
                await widget.service.delete(widget.entry!.reminder.id);
                if (context.mounted) {
                  setState(() => _saved = true);
                  await WidgetsBinding.instance.endOfFrame;
                  if (context.mounted) Navigator.of(context).pop(true);
                }
              },
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _details() => [
    if (_kind.wantsPerson) ...[
      SadafField(label: 'نام شخص (اختیاری)', controller: _person),
      const SizedBox(height: SadafSpace.s4),
    ],
    if (_kind == ReminderKind.birthday) ...[
      SadafField(
        label: 'سال تولد شمسی (برای نمایش سن)',
        controller: _birthYear,
        hint: 'مثلاً ۱۳۷۵',
        error: _birthYearError,
        keyboardType: TextInputType.number,
        onChanged: (_) {
          if (_birthYearError != null) {
            setState(() => _birthYearError = null);
          }
        },
      ),
      const SizedBox(height: SadafSpace.s4),
    ],
    if (_kind.wantsAmount) ...[
      SadafField(
        label: 'مبلغ به تومان (اختیاری)',
        controller: _amount,
        error: _amountError,
        keyboardType: TextInputType.number,
        onChanged: (_) {
          if (_amountError != null) setState(() => _amountError = null);
        },
      ),
      const SizedBox(height: SadafSpace.s4),
    ],
    SadafList(
      children: [
        SadafRow(
          title: 'تکرار',
          caption: _repeat.label,
          icon: Icons.autorenew_outlined,
          showChevron: true,
          onTap: _pickRepeat,
        ),
        SadafRow(
          title: 'اعلان زودتر',
          caption: _advanceLabel,
          icon: Icons.notifications_outlined,
          showChevron: true,
          onTap: _pickAdvance,
        ),
      ],
    ),
    const SizedBox(height: SadafSpace.s4),
    SadafField(label: 'توضیح (اختیاری)', controller: _note),
  ];
}
