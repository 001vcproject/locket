// Stage 6 capture (R-092): Notebook N01-N17 states + add
// morph / swipe motion frames. Inert unless LOCKET_CAPTURE_DIR
// is set. Real Vazirmatn loaded (tofu check mandatory).
// Seeded synthetic data only, never prototype sample data.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/jalali_picker_sheet.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/features/notebook/notebook_page.dart';
import 'package:locket/features/notebook/notes.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/obligations_page.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/design/tokens.dart' show SadafAmbient;
import 'package:material_ui/material_ui.dart';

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
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage6 captures', (tester) async {
    if (dir == null || dir.isEmpty) return;
    await tester.runAsync(() async {
      final loader = FontLoader('Vazirmatn');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final b = await File('assets/fonts/Vazirmatn-$w.ttf').readAsBytes();
        loader.addFont(Future.value(ByteData.view(b.buffer)));
      }
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      final ib = await File(
        '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes();
      icons.addFont(Future.value(ByteData.view(ib.buffer)));
      await icons.load();
      await Directory(dir).create(recursive: true);
    });

    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final boundary = tester.renderObject(
          find.byType(RepaintBoundary).first,
        ) as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var appSeq = 0;
    Widget app(Widget child, {bool tabBar = false}) => RepaintBoundary(
      child: MaterialApp(
        key: ValueKey(appSeq++),
        debugShowCheckedModeBanner: false,
        theme: locketTheme(),
        locale: const Locale('fa', 'IR'),
        builder: (context, c) => SadafAmbient(child: c!),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: child,
            bottomNavigationBar: tabBar
                ? SadafTabBar(
                    selectedIndex: 2,
                    badges: const [0, 0, 0, 0, 0],
                    onSelected: (_) {},
                    items: const [
                      SadafTabItem(Icons.home_outlined, Icons.home, 'خانه'),
                      SadafTabItem(
                        Icons.account_balance_wallet_outlined,
                        Icons.account_balance_wallet,
                        'حساب‌ها',
                      ),
                      SadafTabItem(
                        Icons.note_alt_outlined,
                        Icons.note_alt,
                        'دفترچه',
                      ),
                      SadafTabItem(Icons.lock_outlined, Icons.lock, 'گاوصندوق'),
                      SadafTabItem(
                        Icons.grid_view_outlined,
                        Icons.grid_view,
                        'بیشتر',
                      ),
                    ],
                  )
                : null,
          ),
        ),
      ),
    );

    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final scheduler = _FakeScheduler();
    late NoteEntry checklist;
    late ObligationEntry installment;
    await tester.runAsync(() async {
      final notes = NotesService(db);
      checklist = await notes.create(
        kind: NoteKind.checklist,
        title: 'خرید آخر هفته',
      );
      for (final item in ['شیر و ماست', 'میوه', 'نان سنگک']) {
        await notes.addItem(checklist.note.id, item);
      }
      final items = (await notes.get(checklist.note.id))!.items;
      await notes.setItemDone(items.first.id, true);
      await notes.setPinned(checklist.note.id, true);
      checklist = (await notes.get(checklist.note.id))!;
      await notes.create(
        title: 'ایده‌های هدیه برای مادر',
        body: 'گلدان سفالی، کتاب آشپزی، شال پشمی.',
      );
      await notes.create(
        title: 'شماره‌ی تعمیرکار پکیج',
        body: 'بعد از ظهرها تماس بگیرم.',
      );

      final reminders = RemindersService(db, scheduler: scheduler);
      await reminders.create(
        const ReminderDraft(
          kind: ReminderKind.bill,
          title: 'قبض گاز',
          dueYear: 1405,
          dueMonth: 10,
          dueDay: 5,
          dueHour: 10,
          amountToman: 850000,
        ),
      );
      await reminders.create(
        const ReminderDraft(
          kind: ReminderKind.birthday,
          title: 'تولد سارا',
          dueYear: 1405,
          dueMonth: 10,
          dueDay: 6,
          dueHour: 20,
          repeat: ReminderRepeat.yearly,
          birthYear: 1375,
        ),
      );
      await reminders.create(
        const ReminderDraft(
          kind: ReminderKind.carService,
          title: 'تعویض روغن خودرو',
          dueYear: 1405,
          dueMonth: 10,
          dueDay: 12,
          dueHour: 9,
        ),
      );

      final obligations = ObligationsService(db, scheduler: scheduler);
      installment = await obligations.create(
        const ObligationDraft(
          kind: ObligationKind.installment,
          direction: ObligationDirection.owe,
          title: 'وام خودرو',
          totalToman: 120000000,
          dueYear: 1405,
          dueMonth: 6,
          dueDay: 10,
          installmentCount: 12,
          bankName: 'بانک ملت',
        ),
      );
      for (var i = 0; i < 5; i++) {
        await obligations.recordCashPayment(
          installment.obligation.id,
          amountToman: 10000000,
        );
      }
      await obligations.create(
        const ObligationDraft(
          kind: ObligationKind.debt,
          direction: ObligationDirection.owed,
          title: 'قرض به علی',
          personName: 'علی',
          totalToman: 5000000,
          dueYear: 1405,
          dueMonth: 10,
          dueDay: 15,
        ),
      );
      await obligations.create(
        const ObligationDraft(
          kind: ObligationKind.check,
          direction: ObligationDirection.owe,
          title: 'چک اجاره',
          personName: 'آقای رضایی',
          totalToman: 15000000,
          dueYear: 1405,
          dueMonth: 10,
          dueDay: 4,
        ),
      );
    });

    // N01 notes + add morph frames + N02 kind sheet.
    await tester.pumpWidget(app(NotebookPage(database: db), tabBar: true));
    await tester.pumpAndSettle();
    await shot('n01-notes');
    await tester.tap(find.bySemanticsLabel('یادداشت جدید'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 90));
      await shot('motion-add-$i');
    }
    await tester.pumpAndSettle();
    await shot('n02-kind-picker');
    await tester.tapAt(const Offset(195, 200));
    await tester.pumpAndSettle();

    // N04 note menu.
    await tester.tap(find.byIcon(Icons.more_vert).first);
    await tester.pumpAndSettle();
    await shot('n04-note-menu');
    await tester.tapAt(const Offset(195, 200));
    await tester.pumpAndSettle();

    // N03 checklist editor.
    await tester.pumpWidget(
      app(NoteEditorPage(service: NotesService(db), entry: checklist)),
    );
    await tester.pumpAndSettle();
    await shot('n03-checklist-editor');

    // N06 reminders segment + swipe frames.
    await tester.pumpWidget(
      app(NotebookPage(database: db, initialSegment: 1), tabBar: true),
    );
    await tester.pumpAndSettle();
    await shot('n06-reminders');
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('قبض گاز')),
    );
    for (var i = 0; i < 3; i++) {
      await gesture.moveBy(const Offset(-45, 0));
      await tester.pump(const Duration(milliseconds: 60));
      await shot('motion-swipe-$i');
    }
    await gesture.up();
    await tester.pumpAndSettle();

    // N07 reminder menu.
    await tester.tap(find.bySemanticsLabel('گزینه‌های یادآوری').first);
    await tester.pumpAndSettle();
    await shot('n07-reminder-menu');
    await tester.tapAt(const Offset(195, 150));
    await tester.pumpAndSettle();

    // N08 reminder editor (new).
    await tester.tap(find.bySemanticsLabel('یادآوری جدید'));
    await tester.pumpAndSettle();
    await shot('n08-reminder-editor');

    // N09 Jalali picker with weekday columns.
    await tester.pumpWidget(
      app(
        JalaliPickerSheet(
          initial: const JalaliDate(1405, 10, 6),
          onConfirm: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('n09-jalali-picker');

    // N10 debts segment.
    await tester.pumpWidget(
      app(NotebookPage(database: db, initialSegment: 2), tabBar: true),
    );
    await tester.pumpAndSettle();
    await shot('n10-debts');

    // N11 obligation detail + N13 cash sheet.
    final obligations = ObligationsService(db, scheduler: scheduler);
    await tester.pumpWidget(
      app(
        ObligationDetailPage(
          service: obligations,
          obligationId: installment.obligation.id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('n11-detail');
    await tester.dragUntilVisible(
      find.text('پیوند با تراکنش بانکی'),
      find.byType(ListView).first,
      const Offset(0, -300),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسویه نقدی').last);
    await tester.pumpAndSettle();
    await shot('n13-cash-settlement');
    await tester.tapAt(const Offset(195, 120));
    await tester.pumpAndSettle();

    // N12 obligation editor (installments).
    await tester.pumpWidget(app(ObligationEditorPage(service: obligations)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اقساط'));
    await tester.pumpAndSettle();
    await shot('n12-obligation-editor');
  });
}
