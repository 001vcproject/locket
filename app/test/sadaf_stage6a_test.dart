// Stage 6A (N01-N09) widget tests: Notebook segments switch
// between notes / embedded reminders / embedded obligations,
// Jalali picker weekday alignment, note menu sheet, reminder
// editor validation. Real seeded data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/jalali_picker_sheet.dart';
import 'package:locket/features/notebook/notebook_page.dart';
import 'package:locket/features/notebook/notes.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/features/notebook/reminders_page.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  locale: const Locale('fa', 'IR'),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

class _FakeScheduler implements ReminderScheduler {
  @override
  bool get isSupported => true;
  @override
  Future<void> sync(List<ScheduledReminder> items) async {}
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> canScheduleExact() async => true;
  @override
  Future<void> openExactAlarmSettings() async {}
}

void main() {
  late LocketDatabase db;
  // 2026-12-25 10:00 UTC = 13:30 Tehran = 4 Dey 1405.
  final now = DateTime.utc(2026, 12, 25, 10);

  setUp(() => db = LocketDatabase.memory());
  tearDown(() => db.close());

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('segments switch notes / reminders / debts', (tester) async {
    phone(tester);
    await NotesService(
      db,
      clock: () => now,
    ).create(title: 'ایده‌های هدیه', body: 'گلدان سفالی');
    await RemindersService(
      db,
      clock: () => now,
      scheduler: _FakeScheduler(),
    ).create(
      const ReminderDraft(
        kind: ReminderKind.bill,
        title: 'قبض گاز',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 3,
        dueHour: 10,
        dueMinute: 0,
        repeat: ReminderRepeat.none,
        advanceMinutes: 0,
        amountToman: 500000,
      ),
    );
    await ObligationsService(
      db,
      clock: () => now,
      scheduler: _FakeScheduler(),
    ).create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: 'قرض به علی',
        totalToman: 5000000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 15,
      ),
    );

    await tester.pumpWidget(_app(NotebookPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('دفترچه'), findsOneWidget);
    expect(find.text('ایده‌های هدیه'), findsOneWidget);
    expect(find.text('قبض گاز'), findsNothing);

    await tester.tap(find.text('یادآوری‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('قبض گاز'), findsOneWidget);
    expect(find.text('ایده‌های هدیه'), findsNothing);
    // Embedded: the Notebook header stays, no second header.
    expect(find.text('دفترچه'), findsOneWidget);

    await tester.tap(find.text('بدهی و چک'));
    await tester.pumpAndSettle();
    expect(find.text('قرض به علی'), findsOneWidget);
    expect(find.text('قبض گاز'), findsNothing);

    await tester.tap(find.text('یادداشت‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('ایده‌های هدیه'), findsOneWidget);
  });

  testWidgets('jalali picker aligns days under weekday headers', (
    tester,
  ) async {
    phone(tester);
    // 1 Dey 1405 = 22 Dec 2026, a Tuesday: column 3 when the
    // week starts on Saturday (شنبه 0 .. جمعه 6).
    expect(jalaliFirstDayColumn(1405, 10), 3);
    JalaliDate? confirmed;
    await tester.pumpWidget(
      _app(
        JalaliPickerSheet(
          initial: const JalaliDate(1405, 10, 6),
          onConfirm: (d) => confirmed = d,
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final header in jalaliWeekdayHeaders) {
      expect(find.text(header), findsOneWidget);
    }
    double centerX(Finder f) => tester.getCenter(f).dx;
    // Day 1 under سه‌شنبه (column 3), day 6 under یکشنبه (1).
    expect(
      centerX(find.byKey(const ValueKey('jalali-day-1'))),
      closeTo(centerX(find.byKey(const ValueKey('jalali-weekday-3'))), 1),
    );
    expect(
      centerX(find.byKey(const ValueKey('jalali-day-6'))),
      closeTo(centerX(find.byKey(const ValueKey('jalali-weekday-1'))), 1),
    );
    // Persian digits, month stepper, confirm.
    expect(find.text('دی ۱۴۰۵'), findsOneWidget);
    await tester.tap(find.text('۱۵'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تأیید تاریخ'));
    await tester.pumpAndSettle();
    expect(confirmed, const JalaliDate(1405, 10, 15));

    await tester.tap(find.bySemanticsLabel('ماه بعد'));
    await tester.pumpAndSettle();
    expect(find.text('بهمن ۱۴۰۵'), findsOneWidget);
    await tester.tap(find.text('سال بعد'));
    await tester.pumpAndSettle();
    expect(find.text('بهمن ۱۴۰۶'), findsOneWidget);
  });

  testWidgets('note menu sheet pins from the list', (tester) async {
    phone(tester);
    await NotesService(db, clock: () => now).create(title: 'یادداشت آزمایشی');
    await tester.pumpWidget(_app(NotebookPage(database: db)));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('گزینه‌ها'), findsOneWidget);
    expect(find.text('سنجاق کردن'), findsOneWidget);
    // Chip + swipe label + menu row all carry the word.
    expect(find.text('بایگانی'), findsWidgets);
    expect(find.text('انتقال به سطل'), findsOneWidget);

    await tester.tap(find.text('سنجاق کردن'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.push_pin), findsOneWidget);
    final entries = await NotesService(db).list();
    expect(entries.single.note.pinned, isTrue);
  });

  testWidgets('reminder editor validates title and expands details', (
    tester,
  ) async {
    phone(tester);
    final service = RemindersService(
      db,
      clock: () => now,
      scheduler: _FakeScheduler(),
    );
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) =>
                      ReminderEditorPage(service: service, clock: () => now),
                ),
              ),
              child: const Text('باز کردن ویرایشگر'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کردن ویرایشگر'));
    await tester.pumpAndSettle();
    expect(find.text('یادآوری جدید'), findsOneWidget);
    // Required fields first; details stay folded.
    expect(find.text('تکرار'), findsNothing);

    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(find.text('عنوان یادآوری را بنویس'), findsOneWidget);
    expect(find.text('یادآوری جدید'), findsOneWidget);

    await tester.tap(find.text('جزئیات بیشتر'));
    await tester.pumpAndSettle();
    expect(find.text('نام شخص (اختیاری)'), findsOneWidget);
    expect(find.text('تکرار'), findsOneWidget);
    expect(find.text('اعلان زودتر'), findsOneWidget);
    expect(find.text('توضیح (اختیاری)'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'تمدید بیمه');
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final save = find.widgetWithText(SadafButton, 'ذخیره');
    await tester.scrollUntilVisible(
      save,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('باز کردن ویرایشگر'), findsOneWidget);
    final groups = await service.grouped();
    final all = groups.values.expand((g) => g).toList();
    expect(all.single.reminder.title, 'تمدید بیمه');
  });
}
