// R-096 audit fixes (L-01, L-02, L-04, L-05, L-08, L-09, L-10,
// L-24, L-28, L-29): regression tests converted from the audit
// report's probe scenarios, with assertions. All values synthetic.
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/backup.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/accounting/reconciliation.dart';
import 'package:locket/features/accounting/sender_approval.dart';
import 'package:locket/features/accounting/sms_import.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_parser.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/features/notebook/transaction_linking.dart';

class _FakeScheduler implements ReminderScheduler {
  @override
  bool get isSupported => false;
  @override
  Future<void> sync(List<ScheduledReminder> items) async {}
  @override
  Future<bool> hasPermission() async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<bool> canScheduleExact() async => false;
  @override
  Future<void> openExactAlarmSettings() async {}
}

class _ListProvider implements SmsInboxProvider {
  _ListProvider(this.all);
  final List<RawSms> all;
  final List<DateTime> sinceRequests = [];
  @override
  Future<int?> count({required DateTime since}) async => all.length;
  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async {
    sinceRequests.add(since);
    return all
        .where((s) => !s.receivedAt.isBefore(since))
        .skip(offset)
        .take(limit)
        .toList();
  }
}

final _t0 = DateTime.utc(2026, 1, 10, 8);

String _samanTx(int balance) =>
    'بانک سامان\n'
    'واریز مبلغ 1,000,000 ریال\n'
    'به حساب 1234567890\n'
    'موجودی $balance ریال';

RawSms _sms(String sender, String body, [int minutes = 0]) => RawSms(
  sender: sender,
  body: body,
  receivedAt: _t0.add(Duration(minutes: minutes)),
);

void main() {
  group('L-01 spoofed sender auto-approval', () {
    late LocketDatabase db;
    late SmsInboxProcessor processor;
    late SenderApprovalService senders;

    setUp(() {
      db = LocketDatabase.memory();
      processor = SmsInboxProcessor(db);
      senders = SenderApprovalService(db);
      pendingSmsSenders.value = 0;
    });
    tearDown(() => db.close());

    Future<String> statusOf(String senderId) async =>
        (await db.select(db.smsSenders).get())
            .singleWhere((s) => s.senderId == senderId)
            .status;

    test(
      'copied header from lookalike/numeric senders stays pending',
      () async {
        await processor.process([_sms('SamanBank', _samanTx(5000000))]);
        await senders.approve('SamanBank');
        for (final sender in ['SAMANEH', 'سامانه', '30005555', 'ShopAds']) {
          final result = await processor.process([
            _sms(
              sender,
              _samanTx(900000000 + sender.length),
              5 + sender.length,
            ),
          ]);
          expect(result.recorded, 0, reason: sender);
          expect(await statusOf(sender), 'pending', reason: sender);
        }
        // Only the genuine approved transaction exists; balance intact.
        expect(await db.select(db.bankTransactions).get(), hasLength(1));
        final account = (await db.select(db.bankAccounts).get()).single;
        expect(account.balanceRial, 5000000);
      },
    );

    test('second real sender with same tail still auto-approves', () async {
      await processor.process([_sms('SamanBank', _samanTx(5000000))]);
      await senders.approve('SamanBank');
      final result = await processor.process([
        _sms('Bank.Saman', _samanTx(6000000), 10),
      ]);
      expect(result.recorded, 1);
      expect(await statusOf('Bank.Saman'), 'approved');
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });

    test('exact-token sender with a different tail stays pending', () async {
      await processor.process([_sms('SamanBank', _samanTx(5000000))]);
      await senders.approve('SamanBank');
      final otherAccount = _samanTx(6000000)
          .replaceAll('1234567890', '1234569999');
      final result = await processor.process([
        _sms('Saman2', otherAccount, 10),
      ]);
      expect(result.recorded, 0);
      expect(await statusOf('Saman2'), 'pending');
    });

    test('tail-less Blu: exact alias auto-approves, BluPromo waits', () async {
      const blu =
          'بلوبانک\n'
          'واریز به حساب\n'
          'مبلغ ۲٬۵۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
          'موجودی: ۱۲٬۵۰۰٬۰۰۰ ریال\n'
          '۱۴.۳۲\n'
          '۱۴۰۵.۱۰.۰۳';
      String variant(String balance) => blu.replaceAll('۱۲٬۵۰۰٬۰۰۰', balance);
      await processor.process([_sms('BluBank', blu)]);
      await senders.approve('BluBank');
      final promo = await processor.process([
        _sms('BluPromo', variant('۱۲٬۴۰۰٬۰۰۰'), 10),
      ]);
      expect(promo.recorded, 0);
      expect(await statusOf('BluPromo'), 'pending');
      final exact = await processor.process([
        _sms('blu', variant('۱۲٬۳۰۰٬۰۰۰'), 20),
      ]);
      expect(exact.recorded, 1);
      expect(await statusOf('blu'), 'approved');
    });

    test('one-time sweep does not sweep a numeric sender in', () async {
      const blu =
          'بلوبانک\n'
          'واریز به حساب\n'
          'مبلغ ۱٬۰۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
          'موجودی: ۵٬۰۰۰٬۰۰۰ ریال';
      await processor.process([_sms('30001234', blu)]);
      await processor.process([_sms('BluBank', blu.replaceAll('۵', '۶'), 10)]);
      await senders.approve('BluBank');
      expect(await senders.resolvePendingSameBankSendersOnce(), 0);
      expect(await statusOf('30001234'), 'pending');
    });

    test('exact-token identification units', () {
      for (final sender in ['SAMANEH', 'سامانه', 'Blues', 'Mehrdad']) {
        expect(
          identifyBankConfidently(sender: sender, body: _samanTx(1)).confident,
          isFalse,
          reason: sender,
        );
      }
      expect(identifyBankConfidently(sender: 'Bank.Saman').bank, BankId.saman);
      expect(identifyBankConfidently(sender: 'Bank.Saman').confident, isTrue);
      expect(senderIsExactBankAlias('blu', BankId.blu), isTrue);
      expect(senderIsExactBankAlias('BluBank', BankId.blu), isTrue);
      expect(senderIsExactBankAlias('BluPromo', BankId.blu), isFalse);
      expect(senderIsExactBankAlias('BankMellat2', BankId.mellat), isFalse);
    });
  });

  group('L-02 catch-up scan beyond 500 messages', () {
    test(
      'bank SMS behind 520 personal SMS is found; watermark advances',
      () async {
        final db = LocketDatabase.memory();
        addTearDown(db.close);
        await SmsInboxProcessor(db)
            .process([_sms('SamanBank', _samanTx(5000000))]);
        await SenderApprovalService(db).approve('SamanBank');
        final all = [
          for (var i = 0; i < 520; i++)
            _sms('09120000000', 'سلام خوبی $i', i + 1),
          _sms('SamanBank', _samanTx(7000000), 600),
        ];
        final provider = _ListProvider(all);
        final now = _t0.add(const Duration(days: 1));
        final first = await catchUpSms(db, provider, now: now);
        expect(first.recorded, 1);
        expect(first.ignored, greaterThanOrEqualTo(520));
        expect(await db.select(db.bankTransactions).get(), hasLength(2));

        final watermark = await (db.select(
          db.appMeta,
        )..where((t) => t.key.equals(smsScanWatermarkKey))).getSingle();
        expect(
          DateTime.parse(watermark.value),
          _t0.add(const Duration(minutes: 600)),
        );

        final firstSince = provider.sinceRequests.first;
        provider.sinceRequests.clear();
        final second = await catchUpSms(db, provider, now: now);
        expect(second.recorded, 0);
        expect(provider.sinceRequests.first.isAfter(firstSince), isTrue);
        expect(await db.select(db.bankTransactions).get(), hasLength(2));
      },
    );
  });

  group('L-04 atomic SMS processing', () {
    late LocketDatabase db;
    late SmsInboxProcessor processor;
    late SenderApprovalService senders;

    setUp(() {
      db = LocketDatabase.memory();
      processor = SmsInboxProcessor(db);
      senders = SenderApprovalService(db);
    });
    tearDown(() => db.close());

    Future<void> boomOnTxInsert() => db.customStatement(
      "CREATE TRIGGER boom BEFORE INSERT ON bank_transactions "
      "BEGIN SELECT RAISE(ABORT, 'boom'); END",
    );

    test('failure mid-message rolls back; redelivery records once', () async {
      await processor.process([_sms('SamanBank', _samanTx(5000000))]);
      await senders.approve('SamanBank');
      final next = _sms('SamanBank', _samanTx(6000000), 10);
      await boomOnTxInsert();
      // R-097 M22: a failing message no longer aborts the drain;
      // it is reported failed for redelivery (poison-pill drop
      // only after 3 attempts), still fully rolled back.
      final failedRun = await processor.process([next]);
      expect(failedRun.failed, 1);
      await db.customStatement('DROP TRIGGER boom');
      // Nothing half-landed: no inbox item for the failed message.
      expect(await db.select(db.smsInboxItems).get(), hasLength(1));
      final retry = await processor.process([next]);
      expect(retry.recorded, 1);
      expect(retry.duplicates, 0);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });

    test('approve failure leaves sender pending and items held', () async {
      await processor.process([_sms('SamanBank', _samanTx(5000000))]);
      await boomOnTxInsert();
      await expectLater(senders.approve('SamanBank'), throwsA(anything));
      await db.customStatement('DROP TRIGGER boom');
      final row = (await db.select(db.smsSenders).get()).single;
      expect(row.status, 'pending');
      final item = (await db.select(db.smsInboxItems).get()).single;
      expect(item.status, 'pendingReview');
      expect(await senders.approve('SamanBank'), 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(1));
    });

    test('legacy stuck pendingReview item repairs on redelivery', () async {
      final sms = _sms('SamanBank', _samanTx(5000000));
      await processor.process([sms]);
      await senders.approve('SamanBank');
      // Simulate pre-transaction crash data: item held, no tx.
      await db.delete(db.bankTransactions).go();
      await db
          .update(db.smsInboxItems)
          .write(const SmsInboxItemsCompanion(status: Value('pendingReview')));
      final result = await processor.process([sms]);
      expect(result.duplicates, 1);
      expect(result.recorded, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(1));
    });

    test('concurrent process of one message records exactly once', () async {
      await processor.process([_sms('SamanBank', _samanTx(5000000))]);
      await senders.approve('SamanBank');
      final next = _sms('SamanBank', _samanTx(6000000), 10);
      final results = await Future.wait([
        SmsInboxProcessor(db).process([next]),
        SmsInboxProcessor(db).process([next]),
      ]);
      expect(results.fold<int>(0, (sum, r) => sum + r.recorded), 1);
      expect(results.fold<int>(0, (sum, r) => sum + r.duplicates), 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });
  });

  group('L-05 older-schema backup restore', () {
    const passphrase = 'passphrase-123';
    BackupService service(LocketDatabase db) =>
        BackupService(db, kdfParams: PinKdfParams.test);

    test('backup missing a newer nullable column restores', () async {
      final old = LocketDatabase.memory();
      final reminders = RemindersService(old, scheduler: _FakeScheduler());
      await reminders.create(
        const ReminderDraft(
          kind: ReminderKind.custom,
          title: 'x',
          dueYear: 1404,
          dueMonth: 10,
          dueDay: 21,
        ),
      );
      await old.customStatement(
        'ALTER TABLE reminders DROP COLUMN cash_settled_at',
      );
      await old.customStatement(
        'ALTER TABLE reminders DROP COLUMN cash_settled_occurrence_index',
      );
      final bytes = await service(old).exportEncrypted(passphrase);
      await old.close();

      final db = LocketDatabase.memory();
      addTearDown(db.close);
      final summary = await service(db).restore(bytes, passphrase);
      expect(summary.tableCount, greaterThan(0));
      final restored = (await db.select(db.reminders).get()).single;
      expect(restored.title, 'x');
      expect(restored.cashSettledAt, isNull);
    });

    test(
      'reordered columns restore; unknown/missing-required do not',
      () async {
        // Column order differs (dropped + re-added at the end).
        final reordered = LocketDatabase.memory();
        await reordered.customStatement(
          'ALTER TABLE reminders DROP COLUMN cash_settled_at',
        );
        await reordered.customStatement(
          'ALTER TABLE reminders ADD COLUMN cash_settled_at INTEGER',
        );
        final okBytes = await service(reordered).exportEncrypted(passphrase);
        await reordered.close();

        // Unknown column: incompatible, not "newer version".
        final unknown = LocketDatabase.memory();
        await unknown.customStatement(
          'ALTER TABLE reminders ADD COLUMN mystery TEXT',
        );
        final unknownBytes = await service(unknown).exportEncrypted(passphrase);
        await unknown.close();

        // Missing a required column: incompatible.
        final missing = LocketDatabase.memory();
        await missing.customStatement(
          'ALTER TABLE reminders DROP COLUMN title',
        );
        final missingBytes = await service(missing).exportEncrypted(passphrase);
        await missing.close();

        final db = LocketDatabase.memory();
        addTearDown(db.close);
        await service(db).restore(okBytes, passphrase);
        await expectLater(
          service(db).restore(unknownBytes, passphrase),
          throwsA(
            isA<BackupException>().having(
              (e) => e.kind,
              'kind',
              BackupErrorKind.incompatible,
            ),
          ),
        );

        await expectLater(
          service(db).restore(missingBytes, passphrase),
          throwsA(
            isA<BackupException>().having(
              (e) => e.kind,
              'kind',
              BackupErrorKind.incompatible,
            ),
          ),
        );
      },
    );
  });

  test('L-08 NBSP parses exactly like a space', () {
    expect(normalizeSmsText('a\u00a0b'), 'a b');
    final nbsp = parseBankSms(
      'بانک ملت\nبرداشت\u00a0:\u00a050,000\nمانده\u00a0900,000',
    );
    final space = parseBankSms('بانک ملت\nبرداشت : 50,000\nمانده 900,000');
    expect(nbsp.kind, space.kind);
    expect(nbsp.amountRial, space.amountRial);
    expect(nbsp.balanceRial, 900000);
    expect(nbsp.balanceRial, space.balanceRial);
  });

  group('L-09 deleting a linked obligation', () {
    test('transaction unstamps and can relink; orphans do not block', () async {
      final db = LocketDatabase.memory();
      addTearDown(db.close);
      final scheduler = _FakeScheduler();
      await SmsInboxProcessor(db).process([
        _sms(
          'SamanBank',
          'بانک سامان\nبرداشت مبلغ 1,000,000 ریال\nموجودی 5,000,000 ریال',
        ),
      ]);
      await SenderApprovalService(db).approve('SamanBank');
      final tx = (await db.select(db.bankTransactions).get()).single;
      final obligations = ObligationsService(db, scheduler: scheduler);
      final linking = TransactionLinkingService(db, scheduler: scheduler);
      ObligationDraft draft(String title) => ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: title,
        totalToman: 100000,
        dueYear: 1404,
        dueMonth: 10,
        dueDay: 20,
      );

      final a = await obligations.create(draft('A'));
      await linking.linkObligation(tx.id, a.obligation.id);
      var stamped = (await db.select(db.bankTransactions).get()).single;
      expect(stamped.categorySource, 'link');
      expect(stamped.reason, isNotNull);

      await obligations.delete(a.obligation.id);
      expect((await linking.linkedTarget(tx.id)).isLinked, isFalse);
      stamped = (await db.select(db.bankTransactions).get()).single;
      expect(stamped.categoryId, isNull);
      expect(stamped.reason, isNull);
      final payments = await db.select(db.obligationPayments).get();
      expect(payments.every((p) => p.deletedAt != null), isTrue);

      final b = await obligations.create(draft('B'));
      await linking.linkObligation(tx.id, b.obligation.id);
      expect((await linking.linkedTarget(tx.id)).isLinked, isTrue);

      // Legacy orphan: obligation soft-deleted behind the
      // service's back, payment left alive. Still relinkable.
      await (db.update(db.obligations)
            ..where((t) => t.id.equals(b.obligation.id)))
          .write(ObligationsCompanion(deletedAt: Value(_t0)));
      expect((await linking.linkedTarget(tx.id)).isLinked, isFalse);
      final c = await obligations.create(draft('C'));
      await linking.linkObligation(tx.id, c.obligation.id);
      expect(
        (await linking.linkedTarget(tx.id)).obligation?.obligation.id,
        c.obligation.id,
      );
    });
  });

  test(
    'L-10 reminder body is relative to fire time, not schedule time',
    () async {
      final db = LocketDatabase.memory();
      addTearDown(db.close);
      // Scheduled on 10 Jan, due 11 Jan 09:00 Tehran (21 Dey 1404):
      // the notification fires on the due day and must say «امروز».
      final svc = RemindersService(
        db,
        scheduler: _FakeScheduler(),
        clock: () => DateTime.utc(2026, 1, 10, 8),
      );
      await svc.create(
        const ReminderDraft(
          kind: ReminderKind.custom,
          title: 'x',
          dueYear: 1404,
          dueMonth: 10,
          dueDay: 21,
        ),
      );
      final items = await svc.schedule();
      expect(items.single.fireAtUtc, DateTime.utc(2026, 1, 11, 5, 30));
      expect(items.single.body, contains('امروز'));
      expect(items.single.body, isNot(contains('فردا')));

      // One-day advance notice fires the day before: «فردا» is right.
      final early = RemindersService(
        db,
        scheduler: _FakeScheduler(),
        clock: () => DateTime.utc(2026, 1, 9, 8),
      );
      await early.create(
        const ReminderDraft(
          kind: ReminderKind.custom,
          title: 'y',
          dueYear: 1404,
          dueMonth: 10,
          dueDay: 21,
          advanceMinutes: 1440,
        ),
      );
      final earlyItems = await early.schedule();
      final advance = earlyItems.singleWhere((i) => i.title == 'y');
      expect(advance.body, contains('فردا'));
    },
  );

  group('L-24 identical unstamped balanceless SMS', () {
    const body =
        'بانک سامان\n'
        'برداشت مبلغ 1,000,000 ریال\n'
        'حساب 1234567890';

    test(
      'fingerprint: day-scoped only when unstamped and balanceless',
      () async {
        final day1 = _sms('SamanBank', body);
        final day1Later = _sms('SamanBank', body, 300);
        final day2 = RawSms(
          sender: 'SamanBank',
          body: body,
          receivedAt: _t0.add(const Duration(days: 1)),
        );
        expect(await smsFingerprint(day1), await smsFingerprint(day1Later));
        expect(await smsFingerprint(day1), isNot(await smsFingerprint(day2)));

        // Stamped/balance-carrying bodies keep the legacy fingerprint
        // across days, byte for byte.
        final stamped1 = _sms('SamanBank', _samanTx(5000000));
        final stamped2 = RawSms(
          sender: 'SamanBank',
          body: _samanTx(5000000),
          receivedAt: _t0.add(const Duration(days: 3)),
        );
        expect(await smsFingerprint(stamped1), await smsFingerprint(stamped2));
        final hash = await Sha256().hash(
          utf8.encode('SamanBank|${_samanTx(5000000)}'),
        );
        expect(
          await smsFingerprint(stamped1),
          hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
        );
      },
    );

    test('same movement on two days records twice; same day dedupes', () async {
      final db = LocketDatabase.memory();
      addTearDown(db.close);
      final processor = SmsInboxProcessor(db);
      await processor.process([_sms('SamanBank', body)]);
      await SenderApprovalService(db).approve('SamanBank');
      expect(await db.select(db.bankTransactions).get(), hasLength(1));

      final sameDay = await processor.process([_sms('SamanBank', body, 120)]);
      expect(sameDay.duplicates, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(1));

      final nextDay = await processor.process([
        RawSms(
          sender: 'SamanBank',
          body: body,
          receivedAt: _t0.add(const Duration(days: 1)),
        ),
      ]);
      expect(nextDay.recorded, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });

    test('pre-L-24 legacy fingerprint still dedupes same-day rescan', () async {
      final db = LocketDatabase.memory();
      addTearDown(db.close);
      final processor = SmsInboxProcessor(db);
      await processor.process([_sms('SamanBank', body)]);
      await SenderApprovalService(db).approve('SamanBank');
      // Rewrite stored fingerprints to the legacy sender|body hash,
      // as data stored before L-24 would carry.
      final hash = await Sha256().hash(utf8.encode('SamanBank|$body'));
      final legacy = hash.bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await db
          .update(db.smsInboxItems)
          .write(SmsInboxItemsCompanion(fingerprint: Value(legacy)));
      await db
          .update(db.bankTransactions)
          .write(BankTransactionsCompanion(fingerprint: Value(legacy)));

      final rescan = await processor.process([_sms('SamanBank', body, 60)]);
      expect(rescan.duplicates, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(1));

      final nextDay = await processor.process([
        RawSms(
          sender: 'SamanBank',
          body: body,
          receivedAt: _t0.add(const Duration(days: 1)),
        ),
      ]);
      expect(nextDay.recorded, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });
  });

  test('L-28 previous reminder link is not suggested again', () async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final now = DateTime.utc(2026, 12, 25, 10);
    final scheduler = _FakeScheduler();
    await db
        .into(db.bankAccounts)
        .insert(
          BankAccountsCompanion.insert(
            id: 'a1',
            createdAt: now,
            updatedAt: now,
            bank: 'blu',
            accountTail: const Value('0001'),
          ),
        );
    Future<void> tx(String id, DateTime at) => db
        .into(db.bankTransactions)
        .insert(
          BankTransactionsCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            accountId: 'a1',
            senderId: 'sender',
            fingerprint: id,
            direction: 'debit',
            amountRial: 1000000,
            occurredAt: at,
          ),
        );
    await tx('t1', now);
    await tx('t2', now.add(const Duration(days: 7)));

    final reminders = RemindersService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    final linking = TransactionLinkingService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    final entry = await reminders.create(
      const ReminderDraft(
        kind: ReminderKind.bill,
        title: 'rent',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 10,
        repeat: ReminderRepeat.weekly,
        amountToman: 100000,
      ),
    );
    await linking.linkReminder('t1', entry.reminder.id);
    await linking.linkReminder('t2', entry.reminder.id);

    final rejections = await db.select(db.linkRejections).get();
    expect(
      rejections.any(
        (r) =>
            r.transactionId == 't1' &&
            r.targetKind == 'reminder' &&
            r.targetId == entry.reminder.id &&
            r.deletedAt == null,
      ),
      isTrue,
    );
    final suggestions = await linking.suggestions();
    expect(suggestions.where((s) => s.tx.id == 't1'), isEmpty);
  });

  test('L-29 adjustment never wins latest balance, any row order', () {
    ChainTx main() => ChainTx(
      id: 'main',
      signedRial: -1000000,
      balanceRial: 3500000,
      inTextAt: _t0,
      arrivalAt: _t0,
    );
    ChainTx adjustment() => ChainTx(
      id: 'adj',
      signedRial: -500000,
      balanceRial: 4500000,
      inTextAt: _t0,
      arrivalAt: _t0,
      isAdjustment: true,
    );
    ChainTx before() => ChainTx(
      id: 'before',
      signedRial: 5000000,
      balanceRial: 5000000,
      inTextAt: _t0.subtract(const Duration(days: 1)),
      arrivalAt: _t0.subtract(const Duration(days: 1)),
    );
    const engine = ReconciliationEngine();
    for (final rows in [
      [before(), adjustment(), main()],
      [before(), main(), adjustment()],
      [adjustment(), main(), before()],
    ]) {
      expect(engine.reconcile(rows).certainBalanceRial, 3500000);
    }
  });
}
