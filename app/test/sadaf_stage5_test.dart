// Stage 5 (C01-C14) widget tests: wallet fan + account morph
// entry, segments/banners, transaction pickers + chip flight,
// senders/import/tracking/discrepancy/report surfaces, hidden
// dots. Real seeded data only.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/bank_card_stack.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/features/accounting/accounts_page.dart';
import 'package:locket/features/accounting/categories.dart';
import 'package:locket/features/accounting/discrepancy_page.dart';
import 'package:locket/features/accounting/monthly_report_page.dart';
import 'package:locket/features/accounting/senders_page.dart';
import 'package:locket/features/accounting/sms_import_page.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_tracking_page.dart';
import 'package:locket/features/accounting/transactions_page.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: locketTheme(),
  locale: const Locale('fa', 'IR'),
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
    smsTrackingSetting.value = false;
  });
  tearDown(() => hideAmountsSetting.value = false);

  testWidgets('card stack fans on drag and taps open the card', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    int? tapped;
    Widget card(String name) => SadafBankCard(
      bankName: name,
      figure: '۱۰۰',
      maskedTail: '•••• ۰۰۰۱',
      gradient: const [Color(0xFF1F4FB8), Color(0xFF0E2A6E)],
      unit: true,
    );
    await tester.pumpWidget(
      _wrap(
        Padding(
          padding: const EdgeInsets.all(16),
          child: SadafBankCardStack(
            cards: [card('بانک یک'), card('بانک دو'), card('بانک سه')],
            onTapCard: (i) => tapped = i,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final collapsed = tester.getSize(find.byType(SadafBankCardStack)).height;
    expect(collapsed, 204 + 2 * 56);
    await tester.drag(find.text('بانک سه'), const Offset(0, 220));
    await tester.pumpAndSettle();
    final fanned = tester.getSize(find.byType(SadafBankCardStack)).height;
    expect(fanned, 204 + 2 * 146);
    await tester.tap(find.text('بانک دو'));
    await tester.pumpAndSettle();
    expect(tapped, 1);
  });

  testWidgets('accounts segments, banners, total and hidden dots', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    final now = DateTime.now().toUtc();
    await db
        .into(db.smsSenders)
        .insert(
          SmsSendersCompanion.insert(
            id: 'sender-pending',
            createdAt: now,
            updatedAt: now,
            senderId: 'S-BANK-X',
            bank: 'tejarat',
            status: 'pending',
            firstSeenAt: now,
            lastSeenAt: now,
          ),
        );
    await db
        .into(db.balanceDiscrepancies)
        .insert(
          BalanceDiscrepanciesCompanion.insert(
            id: 'disc-1',
            createdAt: now,
            updatedAt: now,
            accountId: 'account:blu:0001',
            transactionId: 'tx-seed-shop',
            kind: 'balance',
            expectedRial: 10000000,
            actualRial: 9000000,
            diffRial: -1000000,
            detectedAt: now,
          ),
        );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(AccountsPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('حساب‌ها'), findsOneWidget);
    expect(find.text('کارت‌ها'), findsOneWidget);
    expect(find.text('گزارش'), findsOneWidget);
    expect(
      find.text('فرستنده پیامک تازه‌ای در انتظار تأیید است'),
      findsOneWidget,
    );
    expect(find.text('۱ مغایرت نیازمند بررسی'), findsOneWidget);
    expect(find.textContaining('مجموع موجودی ۳ حساب'), findsOneWidget);
    // Eye hides figures as dots, never blur.
    await tester.tap(find.bySemanticsLabel('پنهان کردن مبالغ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('۲۸٬۴۵۰٬۰۰۰'), findsNothing);
    expect(find.textContaining('••••••'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('نمایش مبالغ'));
    await tester.pumpAndSettle();
    // Transactions segment.
    await tester.tap(find.text('تراکنش‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('جست‌وجو در تراکنش‌ها'), findsOneWidget);
    expect(find.text('همه حساب‌ها'), findsOneWidget);
    // Report segment.
    await tester.tap(find.text('گزارش'));
    await tester.pumpAndSettle();
    expect(find.text('روند روزانه'), findsOneWidget);
  });

  testWidgets('transaction detail chip flight updates the tag', (tester) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    await CategoryService(db).ensureSeeded();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(TransactionsView(database: db)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('واریز حقوق').first);
    await tester.pumpAndSettle();
    expect(find.text('بدون دسته'), findsWidgets);
    await tester.tap(find.text('سود بانکی').first);
    await tester.pump(const Duration(milliseconds: 120));
    // Flying chip clone is in the overlay mid-flight.
    expect(find.byType(SadafChip), findsWidgets);
    await tester.pumpAndSettle();
    final tx = await (db.select(
      db.bankTransactions,
    )..where((t) => t.id.equals('tx-seed-salary'))).getSingle();
    expect(tx.categoryId, isNotNull);
  });

  testWidgets('senders, import, tracking, discrepancy, report surfaces', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrap(SmsSendersPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('در انتظار تأیید'), findsOneWidget);
    expect(find.text('تأییدشده'), findsOneWidget);
    expect(find.text('ردشده'), findsOneWidget);
    expect(find.text('وارد کردن سه ماه اخیر'), findsOneWidget);

    await tester.pumpWidget(_wrap(SmsImportPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('پیامک‌های سه ماه اخیر'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(SmsTrackingPage(platform: SmsPlatform(null, false))),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('فقط روی گوشی اندروید'), findsOneWidget);

    final now = DateTime.now().toUtc();
    await db
        .into(db.balanceDiscrepancies)
        .insert(
          BalanceDiscrepanciesCompanion.insert(
            id: 'disc-2',
            createdAt: now,
            updatedAt: now,
            accountId: 'account:blu:0001',
            transactionId: 'tx-seed-shop',
            kind: 'balance',
            expectedRial: 10000000,
            actualRial: 9000000,
            diffRial: -1000000,
            detectedAt: now,
          ),
        );
    await tester.pumpWidget(_wrap(DiscrepancyPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('تأیید اصلاح موجودی'), findsOneWidget);
    await tester.tap(find.text('تأیید اصلاح موجودی'));
    await tester.pumpAndSettle();
    expect(find.text('تأیید اصلاح'), findsOneWidget);
    expect(find.text('انصراف'), findsOneWidget);

    await tester.pumpWidget(_wrap(MonthlyReportPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('گزارش ماهانه'), findsOneWidget);
    expect(find.text('درآمد'), findsWidgets);
    expect(find.text('مانده ماه'), findsOneWidget);
  });

  testWidgets('success overlay draws chain and removes itself', (tester) async {
    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (context) => SadafButton(
            label: 'نمایش',
            onTap: () => showSadafSuccess(
              context,
              label: 'موجودی اصلاح شد',
              kind: SadafSuccessKind.chain,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('نمایش'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('موجودی اصلاح شد'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('موجودی اصلاح شد'), findsNothing);
  });
}
