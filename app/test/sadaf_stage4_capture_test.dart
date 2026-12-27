// Stage 4 capture (R-092): Home H02-H04, search H05,
// notifications H06, deck/digit/frost/arrival motion frames.
// Inert unless LOCKET_CAPTURE_DIR is set. Real Vazirmatn loaded
// (tofu check mandatory).
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/notifications_page.dart';
import 'package:locket/features/home.dart';
import 'package:locket/design/tokens.dart' show SadafAmbient;
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage4 captures', (tester) async {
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
    // Prototype state: five attention kinds, badge 5.
    pendingSmsSenders.value = 1;
    openDiscrepancies.value = 1;
    dueReminders.value = 1;
    linkSuggestions.value = 1;
    dueObligations.value = 1;

    // Full shell through the real unlock flow, seeded accounts.
    await tester.pumpWidget(
      RepaintBoundary(child: await testLockApp(seedAccounts: true)),
    );
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    // Unlock drain refreshed real counters; set the prototype
    // state (five attention kinds) after it.
    pendingSmsSenders.value = 1;
    openDiscrepancies.value = 1;
    dueReminders.value = 1;
    linkSuggestions.value = 1;
    dueObligations.value = 1;
    await tester.pumpAndSettle();
    await shot('home');

    // Deck drag frames: fling the top card to the back.
    final deckCard = find.text('فرستنده پیامک جدید');
    final gesture = await tester.startGesture(tester.getCenter(deckCard));
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(-45, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await shot('deck-frame-$i');
    }
    await gesture.up();
    await tester.pumpAndSettle();
    await shot('home-deck-next');

    // Frost wipe frames + hidden state (dots, not blur).
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 110));
      await shot('frost-frame-$i');
    }
    await tester.pumpAndSettle();
    await shot('home-hidden');
    await tester.tap(find.byIcon(Icons.visibility_off_outlined));
    await tester.pumpAndSettle();

    // Quick actions sheet (H04).
    await tester.tap(find.bySemanticsLabel('افزودن'));
    await tester.pumpAndSettle();
    await shot('quick-actions');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Search (H05): empty hint, results, no result.
    await tester.tap(find.bySemanticsLabel('جست‌وجو'));
    await tester.pumpAndSettle();
    await shot('search-empty');
    await tester.enterText(find.byType(TextField), 'خرید');
    await tester.pumpAndSettle();
    await shot('search-results');
    await tester.enterText(find.byType(TextField), 'چیزیکهنیست');
    await tester.pumpAndSettle();
    await shot('search-none');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // Notifications centre (H06) with the five attention kinds.
    await tester.tap(find.bySemanticsLabel(RegExp('اعلان‌ها، ۵ مورد')));
    await tester.pumpAndSettle();
    await shot('notifications');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    // No-account Home + empty notifications, isolated pages.
    final emptyDb = LocketDatabase.memory();
    addTearDown(emptyDb.close);
    pendingSmsSenders.value = 0;
    openDiscrepancies.value = 0;
    dueReminders.value = 0;
    linkSuggestions.value = 0;
    dueObligations.value = 0;
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: locketTheme(),
          builder: (context, child) => SadafAmbient(child: child!),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: HomePage(database: emptyDb, onGoToTab: (_) {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('home-no-account');

    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: locketTheme(),
          builder: (context, child) => SadafAmbient(child: child!),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: NotificationsPage(database: emptyDb),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('notifications-empty');

    // Notifications attention state (H06): real seeded rows for
    // sender, discrepancy, due reminder and due obligation.
    final attnDb = LocketDatabase.memory();
    addTearDown(attnDb.close);
    await seedSyntheticAccounts(attnDb);
    final attnNow = DateTime.now().toUtc();
    final jalali = jalaliFromGregorian(DateTime.now());
    await tester.runAsync(() async {
      await attnDb
          .into(attnDb.smsSenders)
          .insert(
            SmsSendersCompanion.insert(
              id: 'sender-attn',
              createdAt: attnNow,
              updatedAt: attnNow,
              senderId: 'SAMPLE-BANK',
              bank: 'mellat',
              status: 'pending',
              firstSeenAt: attnNow,
              lastSeenAt: attnNow,
            ),
          );
      await attnDb
          .into(attnDb.balanceDiscrepancies)
          .insert(
            BalanceDiscrepanciesCompanion.insert(
              id: 'disc-attn',
              createdAt: attnNow,
              updatedAt: attnNow,
              accountId: 'account:blu:0001',
              transactionId: 'tx-seed-shop',
              kind: 'balance',
              expectedRial: 10000000,
              actualRial: 9000000,
              diffRial: -1000000,
              detectedAt: attnNow,
            ),
          );
      await attnDb
          .into(attnDb.reminders)
          .insert(
            RemindersCompanion.insert(
              id: 'rem-attn',
              createdAt: attnNow,
              updatedAt: attnNow,
              title: 'پرداخت قبض',
              dueYear: jalali.year,
              dueMonth: jalali.month,
              dueDay: jalali.day,
            ),
          );
      await attnDb
          .into(attnDb.obligations)
          .insert(
            ObligationsCompanion.insert(
              id: 'obl-attn',
              createdAt: attnNow,
              updatedAt: attnNow,
              kind: 'debt',
              direction: 'owe',
              title: 'بدهی نمونه',
              totalRial: 10000000,
              dueYear: jalali.year,
              dueMonth: jalali.month,
              dueDay: jalali.day,
            ),
          );
    });
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: locketTheme(),
          builder: (context, child) => SadafAmbient(child: child!),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: NotificationsPage(
              key: const ValueKey('attn'),
              database: attnDb,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('notifications-attention');

    // SMS arrival + digit roll frames: a new transaction lands
    // while Home is open (balance changes, row enters, dot flies,
    // toast shows).
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: locketTheme(),
          builder: (context, child) => SadafAmbient(child: child!),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: HomePage(database: db, onGoToTab: (_) {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final now = DateTime.now().toUtc();
    await tester.runAsync(() async {
      await db
          .into(db.bankTransactions)
          .insert(
            BankTransactionsCompanion.insert(
              id: 'tx-arrival',
              createdAt: now,
              updatedAt: now,
              accountId: 'account:blu:0001',
              senderId: 'sender',
              fingerprint: 'tx-arrival',
              direction: 'credit',
              amountRial: 50000000,
              typeHint: const Value('salary'),
              occurredAt: now,
            ),
          );
      await (db.update(db.bankAccounts)
            ..where((t) => t.id.equals('account:blu:0001')))
          .write(const BankAccountsCompanion(balanceRial: Value(334500000)));
    });
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 110));
      await shot('arrival-frame-$i');
    }
    await tester.pumpAndSettle(const Duration(seconds: 4));
    expect(tester.takeException(), isNull);
  });
}
