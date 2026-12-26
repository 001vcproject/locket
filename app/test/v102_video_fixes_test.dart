import 'lock_test_support.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/features/accounting/notifications_page.dart';
import 'package:locket/features/accounting/transactions_page.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/money.dart' show toPersianDigits;
import 'package:locket/design/figure.dart' show SadafDigitRoll;
import 'package:material_ui/material_ui.dart';

Future<void> unlock(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(await testLockApp(seedAccounts: true));
  await t.pumpAndSettle();
  for (final d in ['۱', '۲', '۳', '۴']) {
    await t.tap(find.text(d));
    await t.pump();
  }
  await t.pumpAndSettle();
}

void main() {
  test('jalali conversion matches known dates (R-067)', () {
    expect(jalaliFromGregorian(DateTime(2026, 12, 24)).day, 3);
    expect(jalaliFromGregorian(DateTime(2026, 12, 24)).month, 10);
    expect(jalaliFromGregorian(DateTime(2026, 12, 24)).year, 1405);
    expect(jalaliFromGregorian(DateTime(2025, 3, 21)).year, 1404);
    expect(jalaliFromGregorian(DateTime(2025, 3, 21)).day, 1);
    expect(jalaliFromGregorian(DateTime(2024, 3, 20)).year, 1403);
  });

  testWidgets('notifications page shows real data, never sample', (t) async {
    // Phase-5 audit: sample notifications (fake discrepancy,
    // fake device login) were removed; with no database the page
    // is an honest empty state.
    await t.pumpWidget(
      const MaterialApp(locale: Locale('fa', 'IR'), home: NotificationsPage()),
    );
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.construction_outlined), findsNothing);
    expect(find.textContaining('داده نمونه'), findsNothing);
    expect(find.textContaining('اعلانی نیست'), findsOneWidget);
  });

  testWidgets('transactions page is real data, never sample', (t) async {
    // Sample TransactionsView deleted Stage 10 (M09); the real
    // page with no database shows its honest empty state.
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('fa', 'IR'),
        home: TransactionsPage(database: LocketDatabase.memory()),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('داده نمونه'), findsNothing);
    expect(find.text('اسنپ‌فود'), findsNothing);
  });

  testWidgets('accounts: Latin card digits, working card buttons, '
      'transactions segment in-page', (t) async {
    hideAmountsSetting.value = false;
    await unlock(t);
    await t.tap(find.text('حساب‌ها').last);
    await t.pumpAndSettle();
    // Only the masked tail is stored (R-047), Persian digits in
    // the Sadaf design, no full number anywhere.
    expect(find.textContaining('•••• ۰۰۰۳'), findsOneWidget);
    // Eye button hides amounts.
    await t.tap(find.bySemanticsLabel('پنهان کردن مبالغ'));
    await t.pumpAndSettle();
    expect(hideAmountsSetting.value, isTrue);
    await t.tap(find.bySemanticsLabel('نمایش مبالغ'));
    await t.pumpAndSettle();
    expect(hideAmountsSetting.value, isFalse);
    // Front card opens its account page; gear opens settings.
    await t.tap(find.text('بانک ملی ایران'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('تنظیمات کارت'));
    await t.pumpAndSettle();
    expect(find.text('اعلان تراکنش'), findsOneWidget);
    await t.tap(find.text('مشاهده تراکنش‌ها').last);
    await t.pumpAndSettle();
    // Transactions are the real recorded list in-page (step 5.6;
    // search/categories arrive in step 5.7).
    expect(find.byIcon(Icons.construction_outlined), findsNothing);
    expect(find.text('جست‌وجو در تراکنش‌ها'), findsOneWidget);
  });

  testWidgets('home header shows the current Jalali date', (t) async {
    await unlock(t);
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
    // Sadaf header date: weekday, Jalali day and month (H02).
    expect(
      find.text(
        '${weekdays[now.weekday - 1]} '
        '${toPersianDigits('${jalali.day}')} ${jalali.monthName}',
      ),
      findsOneWidget,
    );
    // Hero figure rolls digits; unit sits beside it (H02).
    expect(find.byType(SadafDigitRoll), findsOneWidget);
    expect(find.text('تومان'), findsWidgets);
  });
}
