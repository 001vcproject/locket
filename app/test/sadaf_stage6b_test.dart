// Stage 6 part B (N10-N17) widget tests: cash settlement
// keeps the typed amount (partial allowed, errors keep the
// sheet and its text), link suggestions never link without
// the confirm tap, and per-person net totals render with the
// overall line. Real seeded data only.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/obligations_page.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/features/notebook/transaction_linking.dart';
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

ObligationDraft _draft({
  ObligationDirection direction = ObligationDirection.owe,
  String title = 'بدهی به علی',
  String? personName = 'علی',
  int totalToman = 1000000,
}) => ObligationDraft(
  kind: ObligationKind.debt,
  direction: direction,
  title: title,
  personName: personName,
  totalToman: totalToman,
  dueYear: 1405,
  dueMonth: 10,
  dueDay: 10,
);

void main() {
  late LocketDatabase db;
  late ObligationsService obligations;
  late TransactionLinkingService linking;
  // 2026-12-25 10:00 UTC = 13:30 Tehran = 4 Dey 1405.
  final now = DateTime.utc(2026, 12, 25, 10);

  setUp(() {
    db = LocketDatabase.memory();
    final scheduler = _FakeScheduler();
    obligations = ObligationsService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    linking = TransactionLinkingService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    hideAmountsSetting.value = false;
    dueObligations.value = 0;
    dueReminders.value = 0;
    linkSuggestions.value = 0;
  });
  tearDown(() => db.close());

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  Future<void> seedExactDebit() async {
    await db
        .into(db.bankAccounts)
        .insert(
          BankAccountsCompanion.insert(
            id: 'a1',
            createdAt: now,
            updatedAt: now,
            bank: 'blu',
            accountTail: const Value('0001'),
            balanceRial: const Value(1000000000),
            lastBalanceAt: Value(now),
          ),
        );
    await db
        .into(db.bankTransactions)
        .insert(
          BankTransactionsCompanion.insert(
            id: 't1',
            createdAt: now,
            updatedAt: now,
            accountId: 'a1',
            senderId: 'sender',
            fingerprint: 't1',
            direction: 'debit',
            amountRial: 10000000,
            occurredAt: now,
          ),
        );
  }

  testWidgets('cash settlement keeps the typed amount', (tester) async {
    phone(tester);
    final entry = await obligations.create(_draft());
    await tester.pumpWidget(
      _app(
        ObligationDetailPage(
          service: obligations,
          obligationId: entry.obligation.id,
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('تسویه نقدی'));
    await tester.tap(find.text('تسویه نقدی'));
    await tester.pumpAndSettle();
    expect(find.textContaining('بدون تراکنش بانکی ثبت می‌شود'), findsOneWidget);
    expect(find.textContaining('موجودی بانک‌ها تغییر نمی‌کند'), findsOneWidget);

    // Overpaying is rejected inside the sheet: it stays open
    // and the typed text is untouched.
    final amountField = find.byType(TextField).first;
    await tester.enterText(amountField, '۲۰۰۰۰۰۰');
    await tester.tap(find.text('ثبت تسویه نقدی'));
    await tester.pumpAndSettle();
    expect(
      find.text('مبلغ باید مثبت و حداکثر به اندازه مانده باشد'),
      findsOneWidget,
    );
    expect(find.text('ثبت تسویه نقدی'), findsOneWidget);
    expect(tester.widget<TextField>(amountField).controller!.text, '۲۰۰۰۰۰۰');

    // A partial typed amount is recorded exactly as typed.
    await tester.enterText(amountField, '۴۰۰٬۰۰۰');
    await tester.tap(find.text('ثبت تسویه نقدی'));
    await tester.pumpAndSettle();

    final after = await obligations.get(entry.obligation.id);
    expect(after!.payments.single.amountRial, 4000000);
    expect(after.payments.single.settleKind, 'cash');
    expect(after.remainingRial, 6000000);
    expect(after.status, ObligationStatus.partial);
    // No bank transaction was created.
    expect(await db.select(db.bankTransactions).get(), isEmpty);
  });

  testWidgets('link suggestion links only after confirm', (tester) async {
    phone(tester);
    await seedExactDebit();
    final entry = await obligations.create(_draft());
    await tester.pumpWidget(
      _app(
        ObligationDetailPage(
          service: obligations,
          obligationId: entry.obligation.id,
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The card is shown, but nothing is linked yet.
    expect(find.text('پیشنهاد پیوند'), findsOneWidget);
    expect(find.text('تأیید پیوند'), findsOneWidget);
    expect((await obligations.get(entry.obligation.id))!.payments, isEmpty);
    expect((await linking.linkedTarget('t1')).isLinked, isFalse);

    await tester.ensureVisible(find.text('تأیید پیوند'));
    await tester.tap(find.text('تأیید پیوند'));
    await tester.pumpAndSettle();

    final after = await obligations.get(entry.obligation.id);
    expect(after!.isSettled, isTrue);
    expect(after.payments.single.linkedTransactionId, 't1');
    expect((await linking.linkedTarget('t1')).isLinked, isTrue);
  });

  testWidgets('rejecting a suggestion records no link', (tester) async {
    phone(tester);
    await seedExactDebit();
    final entry = await obligations.create(_draft());
    await tester.pumpWidget(
      _app(
        ObligationDetailPage(
          service: obligations,
          obligationId: entry.obligation.id,
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('رد کردن'), findsOneWidget);

    await tester.ensureVisible(find.text('رد کردن'));
    await tester.tap(find.text('رد کردن'));
    await tester.pumpAndSettle();

    expect(find.text('پیشنهاد پیوند'), findsNothing);
    expect((await obligations.get(entry.obligation.id))!.payments, isEmpty);
    expect((await linking.linkedTarget('t1')).isLinked, isFalse);
  });

  testWidgets('per-person net totals and overall line render', (tester) async {
    phone(tester);
    await obligations.create(_draft());
    await obligations.create(
      _draft(
        direction: ObligationDirection.owed,
        title: 'طلب از علی',
        totalToman: 300000,
      ),
    );
    await obligations.create(
      _draft(title: 'بدهی به رضایی', personName: 'رضایی', totalToman: 500000),
    );
    await tester.pumpWidget(
      _app(
        ObligationsPage(
          database: db,
          scheduler: _FakeScheduler(),
          clock: () => now,
          embedded: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Embedded: no own header (the Notebook segment has it).
    expect(find.text('بدهی‌ها و چک‌ها'), findsNothing);
    expect(find.text('حساب هر شخص'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('رضایی'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('علی'), findsOneWidget);
    expect(find.text('رضایی'), findsOneWidget);
    // Net per person: علی ۷۰۰٬۰۰۰ بدهکارم، رضایی ۵۰۰٬۰۰۰ بدهکارم.
    expect(find.textContaining('۷۰۰٬۰۰۰'), findsWidgets);
    expect(find.textContaining('۵۰۰٬۰۰۰'), findsWidgets);
    await tester.scrollUntilVisible(
      find.textContaining('در مجموع بدهکارم:'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    // formatToman wraps the figure in bidi isolates.
    expect(find.textContaining('در مجموع بدهکارم:'), findsOneWidget);
    expect(find.textContaining('۱٬۲۰۰٬۰۰۰'), findsOneWidget);
  });

  testWidgets('standalone keeps header and add button', (tester) async {
    phone(tester);
    await tester.pumpWidget(
      _app(
        ObligationsPage(
          database: db,
          scheduler: _FakeScheduler(),
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بدهی‌ها و چک‌ها'), findsOneWidget);
    expect(find.bySemanticsLabel('مورد جدید'), findsWidgets);
    expect(
      find.textContaining('هنوز بدهی، قسط یا چکی ثبت نشده است'),
      findsOneWidget,
    );
  });
}
