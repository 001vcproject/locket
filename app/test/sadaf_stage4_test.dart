// Stage 4 (H02-H06) widget tests: deck order/fling, digit
// roll, hidden dots, quick actions, grouped search,
// notifications centre. Real seeded data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/figure.dart';
import 'package:locket/design/priority_deck.dart';
import 'package:locket/features/accounting/notifications_page.dart';
import 'package:locket/features/home.dart';
import 'package:locket/features/search_page.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: locketTheme(),
  builder: (context, c) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
    child: c!,
  ),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  setUp(() {
    pendingSmsSenders.value = 0;
    openDiscrepancies.value = 0;
    dueReminders.value = 0;
    dueObligations.value = 0;
    linkSuggestions.value = 0;
    hideAmountsSetting.value = false;
  });

  testWidgets('priority deck: counter, fling sends top card to back', (
    tester,
  ) async {
    SadafDeckItem item(String title) => SadafDeckItem(
      icon: Icons.info_outline,
      tone: SadafTone.normal,
      title: title,
      subtitle: 'زیرعنوان',
      actionLabel: 'بررسی',
      onAction: () {},
    );
    await tester.pumpWidget(
      _wrap(
        Padding(
          padding: const EdgeInsets.all(16),
          child: SadafPriorityDeck(items: [item('یک'), item('دو'), item('سه')]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('۱ از ۳'), findsOneWidget);
    await tester.fling(find.text('یک'), const Offset(-220, 0), 900);
    await tester.pumpAndSettle();
    expect(find.textContaining('۲ از ۳'), findsOneWidget);
  });

  testWidgets('priority deck reduced motion: counter tap reorders instantly', (
    tester,
  ) async {
    SadafDeckItem item(String title) => SadafDeckItem(
      icon: Icons.info_outline,
      tone: SadafTone.normal,
      title: title,
      subtitle: 'زیرعنوان',
      actionLabel: 'بررسی',
      onAction: () {},
    );
    await tester.pumpWidget(
      _wrap(
        Padding(
          padding: const EdgeInsets.all(16),
          child: SadafPriorityDeck(items: [item('یک'), item('دو')]),
        ),
        reduceMotion: true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('بکش برای مورد بعدی'));
    await tester.pump();
    expect(find.textContaining('۲ از ۲'), findsOneWidget);
  });

  testWidgets('digit roll renders figure with semantics, rolls on change', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const Center(child: SadafDigitRoll(figure: '۱۲٬۳۰۰'))),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('۱۲٬۳۰۰'), findsOneWidget);
    await tester.pumpWidget(
      _wrap(const Center(child: SadafDigitRoll(figure: '۱۲٬۴۰۰'))),
    );
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('۱۲٬۴۰۰'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home: hero, deck order, month tiles, recent, quick actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    pendingSmsSenders.value = 1;
    openDiscrepancies.value = 1;
    await tester.pumpWidget(_wrap(HomePage(database: db, onGoToTab: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('موجودی کل'), findsOneWidget);
    // Digit roll columns split the figure; semantics carry it whole.
    expect(find.bySemanticsLabel(RegExp('۵۰٬۱۱۵٬۰۰۰')), findsOneWidget);
    expect(find.text('فرستنده پیامک جدید'), findsOneWidget);
    expect(find.textContaining('۱ از ۲'), findsOneWidget);
    expect(find.text('خلاصه این ماه (تومان)'), findsOneWidget);
    for (final label in ['واریز', 'برداشت', 'مانده ماه']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.scrollUntilVisible(find.text('تراکنش‌های اخیر'), 200);
    expect(find.text('واریز حقوق'), findsOneWidget);
    // Quick actions sheet (H04).
    await tester.tap(find.bySemanticsLabel('افزودن'));
    await tester.pumpAndSettle();
    for (final label in ['یادداشت', 'یادآوری', 'رمز جدید', 'گزارش ماه']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
  });

  testWidgets('home hidden amounts are dots, not the figure', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    await tester.pumpWidget(_wrap(HomePage(database: db, onGoToTab: (_) {})));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(find.text('••••••••'), findsOneWidget);
    expect(find.text('••••••'), findsWidgets);
    expect(hideAmountsSetting.value, isTrue);
  });

  testWidgets('search groups results and shows honest states', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    await tester.pumpWidget(_wrap(SearchPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.textContaining('عبارت را بنویس'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'خرید');
    await tester.pumpAndSettle();
    expect(find.text('تراکنش‌ها'), findsOneWidget);
    expect(find.text('خرید فروشگاهی'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'چیزیکهنیست');
    await tester.pumpAndSettle();
    expect(find.text('چیزی با این جست‌وجو پیدا نشد.'), findsOneWidget);
  });

  testWidgets('notifications centre empty state and header caption', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await tester.pumpWidget(_wrap(NotificationsPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('اعلان‌ها'), findsOneWidget);
    expect(find.text('موردی نیازمند توجه نیست'), findsOneWidget);
    expect(find.textContaining('اعلانی نیست'), findsOneWidget);
  });
}
