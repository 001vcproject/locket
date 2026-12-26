// Sadaf Jalali date picker sheet, Phase 2 Stage 6 (R-092, N09).
//
// Month/year steppers, Persian digits, confirm button. Weekday
// headers run شنبه..جمعه (Saturday first) and every day sits
// under its real weekday column: the prototype drew the grid
// without alignment, and the owner correction is that the
// alignment must be correct, so the first day is offset by the
// weekday of the 1st of the month.
import 'package:material_ui/material_ui.dart';

import '../core/jalali.dart';
import '../core/money.dart' show toPersianDigits;
import 'accounting_ui.dart' show sadafText;
import 'components.dart';
import 'motion.dart';
import 'surfaces.dart';
import 'tokens.dart';

/// Weekday headers, Saturday first (Persian week).
const jalaliWeekdayHeaders = <String>[
  'شنبه',
  'یکشنبه',
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنجشنبه',
  'جمعه',
];

/// Column (0 = شنبه .. 6 = جمعه) of the 1st of Jalali [year]/[month].
int jalaliFirstDayColumn(int year, int month) {
  // DateTime.weekday: Monday 1 .. Sunday 7; Saturday is 6.
  final weekday = gregorianFromJalali(JalaliDate(year, month, 1)).weekday;
  return (weekday + 1) % 7;
}

/// Opens the picker as a Sadaf sheet; resolves to the confirmed
/// date, or null when dismissed.
Future<JalaliDate?> showJalaliPickerSheet(
  BuildContext context, {
  required JalaliDate initial,
  String title = 'تاریخ شمسی',
}) => showSadafSheet<JalaliDate>(
  context,
  semanticLabel: title,
  child: JalaliPickerSheet(
    initial: initial,
    title: title,
    onConfirm: (date) => Navigator.of(context).pop(date),
  ),
);

/// The picker body, usable inside any sheet. [onConfirm] receives
/// the selected date when «تأیید تاریخ» is tapped.
class JalaliPickerSheet extends StatefulWidget {
  const JalaliPickerSheet({
    super.key,
    required this.initial,
    required this.onConfirm,
    this.title = 'تاریخ شمسی',
  });

  final JalaliDate initial;
  final ValueChanged<JalaliDate> onConfirm;
  final String title;

  @override
  State<JalaliPickerSheet> createState() => _JalaliPickerSheetState();
}

class _JalaliPickerSheetState extends State<JalaliPickerSheet> {
  late int _year = widget.initial.year;
  late int _month = widget.initial.month;
  late int _day = widget.initial.day;

  void _shiftMonth(int delta) {
    SadafHaptic.tick();
    setState(() {
      final total = _year * 12 + (_month - 1) + delta;
      _year = total ~/ 12;
      _month = total % 12 + 1;
      final days = jalaliMonthDays(_year, _month);
      if (_day > days) _day = days;
    });
  }

  void _shiftYear(int delta) {
    SadafHaptic.tick();
    setState(() {
      _year += delta;
      final days = jalaliMonthDays(_year, _month);
      if (_day > days) _day = days;
    });
  }

  @override
  Widget build(BuildContext context) {
    final days = jalaliMonthDays(_year, _month);
    final offset = jalaliFirstDayColumn(_year, _month);
    final cells = offset + days;
    final rows = (cells + 6) ~/ 7;
    return Padding(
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
            widget.title,
            style: sadafText(SadafType.title, FontWeight.w800),
          ),
          const SizedBox(height: SadafSpace.s3),
          Row(
            children: [
              // RTL: the first control sits at the right and steps
              // to the previous month; the last steps forward.
              SadafIconButton(
                icon: Icons.chevron_left,
                label: 'ماه قبل',
                glass: true,
                onTap: () => _shiftMonth(-1),
              ),
              Expanded(
                child: Text(
                  '${JalaliDate.monthNames[_month - 1]} '
                  '${toPersianDigits('$_year')}',
                  textAlign: TextAlign.center,
                  style: sadafText(SadafType.title, FontWeight.w800),
                ),
              ),
              SadafIconButton(
                icon: Icons.chevron_right,
                label: 'ماه بعد',
                glass: true,
                onTap: () => _shiftMonth(1),
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s1),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _yearStep('سال قبل', () => _shiftYear(-1)),
              _yearStep('سال بعد', () => _shiftYear(1)),
            ],
          ),
          const SizedBox(height: SadafSpace.s3),
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      key: ValueKey('jalali-weekday-$i'),
                      jalaliWeekdayHeaders[i],
                      maxLines: 1,
                      textAlign: TextAlign.center,
                      style: sadafText(
                        SadafType.cap,
                        FontWeight.w700,
                        SadafColor.ink2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: SadafSpace.s2),
          for (var row = 0; row < rows; row++) ...[
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(child: _cell(row * 7 + col, offset, days)),
              ],
            ),
            if (row < rows - 1) const SizedBox(height: SadafSpace.s1),
          ],
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: 'تأیید تاریخ',
            onTap: () {
              SadafHaptic.tap();
              widget.onConfirm(JalaliDate(_year, _month, _day));
            },
          ),
        ],
      ),
    );
  }

  Widget _yearStep(String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SadafSpace.s3,
          vertical: SadafSpace.s2,
        ),
        child: Text(
          label,
          style: sadafText(
            SadafType.sm,
            FontWeight.w700,
            SadafColor.accentText,
          ),
        ),
      ),
    ),
  );

  Widget _cell(int index, int offset, int days) {
    final day = index - offset + 1;
    if (day < 1 || day > days) return const SizedBox(height: 44);
    final selected = day == _day;
    final weekday = jalaliWeekdayHeaders[index % 7];
    return Semantics(
      button: true,
      selected: selected,
      label:
          '$weekday ${toPersianDigits('$day')} '
          '${JalaliDate.monthNames[_month - 1]} ${toPersianDigits('$_year')}',
      child: GestureDetector(
        onTap: () {
          SadafHaptic.tick();
          setState(() => _day = day);
        },
        child: Container(
          key: ValueKey('jalali-day-$day'),
          height: 44,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? SadafColor.ink : SadafColor.surface,
            border: Border.all(color: SadafColor.edge),
          ),
          alignment: Alignment.center,
          child: Text(
            toPersianDigits('$day'),
            style: sadafText(
              SadafType.body,
              selected ? FontWeight.w800 : FontWeight.w500,
              selected ? SadafColor.on : SadafColor.ink,
            ),
          ),
        ),
      ),
    );
  }
}
