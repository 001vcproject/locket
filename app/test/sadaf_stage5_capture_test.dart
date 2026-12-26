// Stage 5 capture (R-092): Accounts C01-C14 states + fan /
// morph / chip-flight / scan / success motion frames.
// Inert unless LOCKET_CAPTURE_DIR is set. Real Vazirmatn loaded
// (tofu check mandatory). Seeded synthetic data only.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/features/accounting/accounts_page.dart';
import 'package:locket/features/accounting/categories.dart';
import 'package:locket/features/accounting/discrepancy_page.dart';
import 'package:locket/features/accounting/monthly_report_page.dart';
import 'package:locket/features/accounting/senders_page.dart';
import 'package:locket/features/accounting/sms_import.dart';
import 'package:locket/features/accounting/sms_import_page.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_tracking_page.dart';
import 'package:locket/design/tokens.dart' show SadafAmbient;
import 'package:material_ui/material_ui.dart';

class _FakePlatform extends SmsPlatform {
  _FakePlatform({required this.supported, required this.granted})
    : super(null, supported);
  final bool supported;
  final bool granted;
  Completer<bool>? requestGate;
  @override
  bool get isSupported => supported;
  @override
  Future<bool> hasPermission() async => granted;
  @override
  Future<bool> requestPermission() =>
      requestGate?.future ?? Future.value(granted);
}

class _ScanProvider implements SmsInboxProvider {
  _ScanProvider(this.total, this.firstPage);
  final int total;
  final int firstPage;
  final gate = Completer<List<RawSms>>();
  int calls = 0;
  @override
  Future<int?> count({required DateTime since}) async => total;
  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) {
    calls++;
    if (calls == 1) {
      return Future.value([
        for (var i = 0; i < firstPage; i++)
          RawSms(
            sender: 'AD-$i',
            body: 'پیام تبلیغاتی',
            receivedAt: DateTime.now().subtract(Duration(hours: i + 1)),
          ),
      ]);
    }
    return gate.future;
  }
}

Future<void> _seed(LocketDatabase db) async {
  final now = DateTime.now().toUtc();
  await CategoryService(db).ensureSeeded();
  Future<void> account(String bank, String tail, int toman) => db
      .into(db.bankAccounts)
      .insert(
        BankAccountsCompanion.insert(
          id: 'account:$bank:$tail',
          createdAt: now,
          updatedAt: now,
          bank: bank,
          accountTail: Value(tail),
          balanceRial: Value(toman * 10),
          lastBalanceAt: Value(now),
          senderId: Value('S-BANK-${bank.toUpperCase()}'),
        ),
      );
  await account('mellat', '4128', 48250000);
  await account('melli', '7703', 12480000);
  await account('resalat', '2251', 6900000);
  await account('saderat', '9016', 2150000);
  Future<void> tx(
    String id,
    String accountId,
    String direction,
    int toman, {
    String? merchant,
    String? typeHint,
    String? categoryId,
    String? transferGroupId,
    int hoursAgo = 1,
    int? balanceToman,
  }) => db
      .into(db.bankTransactions)
      .insert(
        BankTransactionsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          accountId: accountId,
          senderId: 'sender',
          fingerprint: id,
          direction: direction,
          amountRial: toman * 10,
          merchant: Value(merchant),
          typeHint: Value(typeHint),
          categoryId: Value(categoryId),
          transferGroupId: Value(transferGroupId),
          balanceRial: Value(balanceToman == null ? null : balanceToman * 10),
          channel: const Value('پایانه فروشگاهی'),
          occurredAt: now.subtract(Duration(hours: hoursAgo)),
        ),
      );
  await tx(
    'tx-shop',
    'account:mellat:4128',
    'debit',
    685000,
    merchant: 'خرید از فروشگاه رفاه',
    typeHint: 'purchase',
    balanceToman: 48250000,
  );
  await tx(
    'tx-salary',
    'account:mellat:4128',
    'credit',
    32000000,
    typeHint: 'salary',
    categoryId: 'category:salary',
    hoursAgo: 8,
    balanceToman: 48935000,
  );
  await tx(
    'tx-transfer',
    'account:melli:7703',
    'debit',
    5000000,
    typeHint: 'transfer',
    transferGroupId: 'grp-1',
    hoursAgo: 26,
    balanceToman: 12480000,
  );
  await tx(
    'tx-internet',
    'account:resalat:2251',
    'debit',
    420000,
    merchant: 'خرید اینترنتی',
    typeHint: 'internetPurchase',
    categoryId: 'category:daily-shopping',
    hoursAgo: 30,
  );
  await tx(
    'tx-bill',
    'account:mellat:4128',
    'debit',
    312000,
    merchant: 'پرداخت قبض برق',
    categoryId: 'category:bills',
    hoursAgo: 72,
    balanceToman: 48250000,
  );
  Future<void> sender(String id, String bank, String status) => db
      .into(db.smsSenders)
      .insert(
        SmsSendersCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          senderId: id,
          bank: bank,
          status: status,
          firstSeenAt: now,
          lastSeenAt: now,
        ),
      );
  await sender('S-BANK-A', 'tejarat', 'pending');
  await sender('S-BANK-M', 'mellat', 'approved');
  await sender('S-ADS', 'unknown', 'rejected');
  await db
      .into(db.smsInboxItems)
      .insert(
        SmsInboxItemsCompanion.insert(
          id: 'held-1',
          createdAt: now,
          updatedAt: now,
          sender: 'S-BANK-A',
          kind: 'transaction',
          fingerprint: 'held-1',
          receivedAt: now,
          bank: 'tejarat',
          direction: const Value('debit'),
          amountRial: const Value(2500000),
          balanceRial: const Value(90000000),
          accountTail: const Value('5510'),
          status: 'held',
        ),
      );
  await db
      .into(db.balanceDiscrepancies)
      .insert(
        BalanceDiscrepanciesCompanion.insert(
          id: 'disc-1',
          createdAt: now,
          updatedAt: now,
          accountId: 'account:melli:7703',
          transactionId: 'tx-transfer',
          kind: 'balance',
          expectedRial: 134800000,
          actualRial: 124800000,
          diffRial: -10000000,
          detectedAt: now,
        ),
      );
}

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage5 captures', (tester) async {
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
    hideAmountsSetting.value = false;
    pendingSmsSenders.value = 1;
    openDiscrepancies.value = 1;
    dueReminders.value = 1;
    linkSuggestions.value = 1;
    dueObligations.value = 1;

    Widget app(Widget child, {bool tabBar = false}) => RepaintBoundary(
      child: MaterialApp(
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
                    selectedIndex: 1,
                    badges: const [0, 5, 0, 0, 0],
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
    await tester.runAsync(() => _seed(db));

    // C01 accounts + fan frames + morph to account page.
    await tester.pumpWidget(app(AccountsPage(database: db), tabBar: true));
    await tester.pumpAndSettle();
    await shot('accounts');
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('بانک صادرات ایران')),
    );
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, 55));
      await tester.pump(const Duration(milliseconds: 60));
      await shot('fan-frame-$i');
    }
    await gesture.up();
    await tester.pumpAndSettle();
    await shot('accounts-fanned');
    await tester.tap(find.text('بانک ملت').first);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 90));
      await shot('morph-frame-$i');
    }
    await tester.pumpAndSettle();
    await shot('account-page');
    // C02 card settings, C03 bank picker.
    await tester.tap(find.bySemanticsLabel('تنظیمات کارت'));
    await tester.pumpAndSettle();
    await shot('card-settings');
    await tester.tap(find.text('بانک این حساب'));
    await tester.pumpAndSettle();
    await shot('bank-picker');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // C04 transactions + C05 pickers + C06 detail + chip flight.
    await tester.tap(find.text('تراکنش‌ها'));
    await tester.pumpAndSettle();
    await shot('transactions');
    await tester.tap(find.text('دسته').first);
    await tester.pumpAndSettle();
    await shot('category-filter');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('همه حساب‌ها'));
    await tester.pumpAndSettle();
    await shot('account-filter');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('خرید از فروشگاه رفاه').first);
    await tester.pumpAndSettle();
    await shot('tx-detail');
    await tester.tap(find.text('خوراک و رستوران').first);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 130));
      await shot('chip-frame-$i');
    }
    await tester.pumpAndSettle();
    // C07 new category, C08 edit categories + rename.
    await tester.scrollUntilVisible(
      find.text('دسته تازه'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('دسته تازه'));
    await tester.pumpAndSettle();
    await shot('new-category');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('ویرایش دسته‌ها'),
      -200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('ویرایش دسته‌ها'));
    await tester.pumpAndSettle();
    await shot('edit-categories');
    await tester.tap(find.text('خوراک و رستوران').last);
    await tester.pumpAndSettle();
    await shot('rename-category');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // Internal transfer detail: let the toast expire, tap the row.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await tester.tap(find.text('انتقال داخلی').last);
    await tester.pumpAndSettle();
    await shot('tx-internal');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // Report segment.
    await tester.tap(find.text('گزارش'));
    await tester.pumpAndSettle();
    await shot('report');

    // Empty states.
    final emptyDb = LocketDatabase.memory();
    addTearDown(emptyDb.close);
    pendingSmsSenders.value = 0;
    openDiscrepancies.value = 0;
    dueReminders.value = 0;
    linkSuggestions.value = 0;
    dueObligations.value = 0;
    await tester.pumpWidget(
      app(
        AccountsPage(key: const ValueKey('empty'), database: emptyDb),
        tabBar: true,
      ),
    );
    await tester.pumpAndSettle();
    await shot('accounts-empty');
    await tester.tap(find.text('تراکنش‌ها'));
    await tester.pumpAndSettle();
    await shot('transactions-empty');
    await tester.pumpWidget(app(SmsSendersPage(database: emptyDb)));
    await tester.pumpAndSettle();
    await shot('senders-empty');
    await tester.pumpWidget(app(const SmsSendersPage()));
    await tester.pumpAndSettle();
    await shot('senders-locked');
    await tester.pumpWidget(app(const MonthlyReportPage()));
    await tester.pumpAndSettle();
    await shot('report-locked');

    // C09 senders seeded.
    pendingSmsSenders.value = 1;
    await tester.pumpWidget(app(SmsSendersPage(database: db)));
    await tester.pumpAndSettle();
    await shot('senders');

    // C10 import states.
    smsTrackingSetting.value = true;
    await tester.pumpWidget(
      app(
        SmsImportPage(
          database: db,
          platform: _FakePlatform(supported: true, granted: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('import-idle');
    await tester.pumpWidget(
      app(
        SmsImportPage(
          database: db,
          platform: _FakePlatform(supported: false, granted: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('import-windows');
    smsTrackingSetting.value = false;
    await tester.pumpWidget(
      app(
        SmsImportPage(
          database: db,
          platform: _FakePlatform(supported: true, granted: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('import-noperm');
    smsTrackingSetting.value = true;
    final scan = _ScanProvider(240, 100);
    await tester.pumpWidget(
      app(
        SmsImportPage(
          database: db,
          provider: scan,
          platform: _FakePlatform(supported: true, granted: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('شروع وارد کردن سه ماه اخیر'));
    await tester.pump(const Duration(milliseconds: 300));
    await shot('import-running');
    await shot('scan-frame-0');
    await tester.pump(const Duration(milliseconds: 200));
    await shot('scan-frame-1');
    await tester.scrollUntilVisible(find.text('لغو وارد کردن'), 120);
    await tester.tap(find.text('لغو وارد کردن'));
    scan.gate.complete(const []);
    await tester.pumpAndSettle();
    await shot('import-cancelled');
    // Done state: small provider completes.
    final done = _ScanProvider(2, 2);
    done.gate.complete(const []);
    await tester.pumpWidget(
      app(
        SmsImportPage(
          key: const ValueKey('done'),
          database: db,
          provider: done,
          platform: _FakePlatform(supported: true, granted: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('شروع وارد کردن سه ماه اخیر'));
    await tester.pump(const Duration(milliseconds: 650));
    await shot('success-frame');
    await tester.pumpAndSettle();
    await shot('import-done');

    // C11 tracking states.
    smsTrackingSetting.value = false;
    await tester.pumpWidget(
      app(
        SmsTrackingPage(
          platform: _FakePlatform(supported: true, granted: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('tracking-off');
    final reqPlatform = _FakePlatform(supported: true, granted: false)
      ..requestGate = Completer<bool>();
    await tester.pumpWidget(
      app(SmsTrackingPage(key: const ValueKey('req'), platform: reqPlatform)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('روشن کردن و دادن اجازه'));
    await tester.pump(const Duration(milliseconds: 200));
    await shot('tracking-req');
    reqPlatform.requestGate!.complete(true);
    await tester.pumpAndSettle();
    await shot('tracking-on');
    smsTrackingSetting.value = true;
    await tester.pumpWidget(
      app(
        SmsTrackingPage(
          key: const ValueKey('denied'),
          platform: _FakePlatform(supported: true, granted: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('tracking-denied');
    await tester.pumpWidget(
      app(
        SmsTrackingPage(
          platform: _FakePlatform(supported: false, granted: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('tracking-windows');
    smsTrackingSetting.value = false;

    // C12 discrepancy states + C13 confirm sheet.
    await tester.pumpWidget(app(DiscrepancyPage(database: db)));
    await tester.pumpAndSettle();
    await shot('discrepancy');
    await tester.tap(find.text('تأیید اصلاح موجودی'));
    await tester.pumpAndSettle();
    await shot('confirm-adjustment');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    for (final (status, name) in [
      ('reviewed', 'discrepancy-reviewed'),
      ('rejected', 'discrepancy-rejected'),
      ('adjusted', 'discrepancy-adjusted'),
      ('resolved', 'discrepancy-completed'),
    ]) {
      await tester.runAsync(() async {
        await (db.update(db.balanceDiscrepancies)
              ..where((t) => t.id.equals('disc-1')))
            .write(BalanceDiscrepanciesCompanion(status: Value(status)));
      });
      await tester.pumpWidget(
        app(DiscrepancyPage(key: ValueKey(name), database: db)),
      );
      await tester.pumpAndSettle();
      await shot(name);
    }
    await tester.pumpWidget(app(DiscrepancyPage(database: emptyDb)));
    await tester.pumpAndSettle();
    await shot('discrepancy-empty');
    await tester.pumpWidget(app(const DiscrepancyPage()));
    await tester.pumpAndSettle();
    await shot('discrepancy-locked');

    // Report empty month (standalone page, previous month).
    await tester.pumpWidget(app(MonthlyReportPage(database: emptyDb)));
    await tester.pumpAndSettle();
    await shot('report-empty');
    expect(tester.takeException(), isNull);
  });
}
