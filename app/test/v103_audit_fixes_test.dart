// R-068 full video audit fixes.
import 'lock_test_support.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/features/accounting/senders_page.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/more.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _unlock(WidgetTester tester) async {
  await tester.pumpWidget(await testLockApp());
  await tester.pumpAndSettle();
  for (final d in ['۱', '۲', '۳', '۴']) {
    await tester.tap(find.text(d));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    pendingSmsSenders.value = 0;
    autoLockSetting.value = '۵ دقیقه';
  });

  testWidgets('global search shows no sample transactions', (tester) async {
    // Phase-6 audit: with a real database, global search lists
    // real rows only; the old sample salary row is gone.
    await _unlock(tester);
    await tester.tap(find.bySemanticsLabel('جست‌وجو'));
    await tester.pumpAndSettle();
    expect(find.text('داده نمونه'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'حقوق');
    await tester.pumpAndSettle();
    expect(find.text('واریز حقوق'), findsNothing);
  });

  testWidgets('notebook is real notes since step 6.1, not sample rows', (
    tester,
  ) async {
    await _unlock(tester);
    await tester.tap(find.text('دفترچه').last);
    await tester.pumpAndSettle();
    expect(find.text('یادداشت نمونه'), findsNothing);
    await tester.tap(find.bySemanticsLabel('یادداشت جدید'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادداشت جدید').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'عنوان'),
      'یادداشت واقعی',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.bySemanticsLabel('بازگشت'));
    await tester.pumpAndSettle();
    expect(find.text('یادداشت واقعی'), findsOneWidget);
  });

  testWidgets('sender approve/reject are labeled and clear the badge count', (
    tester,
  ) async {
    // Step 5.3: the page is real now; seed two pending senders
    // through the inbox processor with synthetic messages.
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    const body =
        'بلوبانک\nواریز به حساب\n'
        'مبلغ ۱٬۰۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
        'موجودی: ۵٬۰۰۰٬۰۰۰ ریال\n۱۴.۳۲\n۱۴۰۵.۱۰.۰۳';
    await SmsInboxProcessor(db).process([
      RawSms(sender: 'SEPAH', body: body, receivedAt: DateTime.utc(2026)),
      RawSms(
        sender: 'RefahBank',
        body: body,
        receivedAt: DateTime.utc(2026, 1, 2),
      ),
    ]);
    expect(pendingSmsSenders.value, 2);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SmsSendersPage(database: db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // One button per pending sender. Swipe-action labels only
    // appear mid-drag since R-095/C1 (the revealed label must
    // match the executed action), not at rest.
    expect(find.text('تأیید'), findsNWidgets(2));
    expect(find.text('رد'), findsNWidgets(2));
    await tester.tap(find.text('تأیید').first);
    await tester.pumpAndSettle();
    expect(pendingSmsSenders.value, 1);
    await tester.tap(find.text('رد').first);
    await tester.pumpAndSettle();
    expect(pendingSmsSenders.value, 0);
    expect(find.text('فرستنده‌ای در انتظار تأیید نیست.'), findsOneWidget);
    // Rejected sender sits in its own section (R-021).
    expect(find.text('ردشده'), findsOneWidget);
  });

  testWidgets('choice sheet pick sticks in shared settings', (tester) async {
    addTearDown(() => autoLockSetting.value = '۵ دقیقه');
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('fa', 'IR'),
        home: SettingsGroupPage(groupId: 'security'),
      ),
    );
    await tester.tap(find.text('قفل خودکار'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('۱ دقیقه'));
    await tester.pumpAndSettle();
    expect(autoLockSetting.value, '۱ دقیقه');
  });

  testWidgets('notifications bell opens the real center', (tester) async {
    // Phase-5 audit: the bell badge is pending senders + open
    // discrepancies (both zero here), and the center shows the
    // honest empty state instead of sample notifications.
    pendingSmsSenders.value = 0;
    openDiscrepancies.value = 0;
    await _unlock(tester);
    await tester.tap(find.bySemanticsLabel('اعلان‌ها، ۰ مورد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('اعلانی نیست'), findsOneWidget);
    expect(find.textContaining('داده نمونه'), findsNothing);
  });
}
