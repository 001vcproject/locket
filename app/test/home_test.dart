import 'lock_test_support.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/home.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Home Pearl glass hero with month tiles', (tester) async {
    var tab = -1;
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    pendingSmsSenders.value = 0;
    openDiscrepancies.value = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomePage(database: db, onGoToTab: (i) => tab = i),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('سلام'), findsOneWidget);
    expect(find.bySemanticsLabel('جست‌وجو'), findsOneWidget);
    expect(find.bySemanticsLabel('اعلان‌ها، ۰ مورد'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('۵۰٬۱۱۵٬۰۰۰')), findsOneWidget);
    for (final label in [
      'خلاصه این ماه (تومان)',
      'واریز',
      'برداشت',
      'مانده ماه',
      'تراکنش‌های اخیر',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(tab, -1);
    await tester.scrollUntilVisible(find.text('واریز حقوق'), 200);
    expect(find.text('واریز حقوق'), findsOneWidget);
  });

  testWidgets('large text: summary amount stacks below its label', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomePage(database: db, onGoToTab: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('برداشت'), 300);
    await tester.pumpAndSettle();
    final amount = find.textContaining('۶٬۴۲۰٬۰۰۰').first;
    // Amount below the label instead of touching it (audit).
    expect(
      tester.getTopLeft(amount).dy,
      greaterThan(tester.getBottomLeft(find.text('برداشت')).dy - 1),
    );
  });

  testWidgets('Home is first tab after unlock', (tester) async {
    await tester.pumpWidget(await testLockApp());
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('موجودی کل'), findsOneWidget);
  });
}
