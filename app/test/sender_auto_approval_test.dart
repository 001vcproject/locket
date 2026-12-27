import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/accounting/sender_approval.dart';
import 'package:locket/features/accounting/sms_import.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_parser.dart';

/// R-094 part 1, hardened by audit L-01: a new sender whose ID
/// exactly names the same bank as an already-approved sender
/// (with tail/exact-alias corroboration) must not block
/// transactions pending approval. Body-only, substring and
/// numeric senders still wait,
/// a rejected sender of that bank blocks auto-approval, revoking
/// an auto-approved sender stops it, and an existing pending
/// same-bank sender resolves on update without duplicates.
/// All message values are synthetic.
const _bluBody =
    'بلوبانک\n'
    'واریز به حساب\n'
    'مبلغ ۲٬۵۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
    'موجودی: ۱۲٬۵۰۰٬۰۰۰ ریال\n'
    '۱۴.۳۲\n'
    '۱۴۰۵.۱۰.۰۳';

String _bluVariant(String amount, String balance) =>
    'بلوبانک\n'
    'برداشت از حساب\n'
    'مبلغ $amount ریال از حساب شما کسر شد\n'
    'موجودی: $balance ریال\n'
    '۱۵.۰۰\n'
    '۱۴۰۵.۱۰.۰۴';

const _melliBody =
    'بانک ملی ایران\n'
    'برداشت: -2,000,000\n'
    'حساب: ****4321\n'
    'مانده: 8,000,000\n'
    '1003-14:32';

RawSms _sms(String sender, String body, [DateTime? at]) => RawSms(
  sender: sender,
  body: body,
  receivedAt: at ?? DateTime.utc(2026, 12, 24, 11),
);

class _FakeInbox implements SmsInboxProvider {
  _FakeInbox(this.messages);
  final List<RawSms> messages;
  @override
  Future<int?> count({required DateTime since}) async => null;
  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async => messages.skip(offset).take(limit).toList();
}

void main() {
  group('confident bank identification (R-094)', () {
    test('numeric sender with bank header body is NOT confident (L-01)', () {
      // The body header still names the bank for the review
      // screen, but anyone can copy a header: body-only evidence
      // is never confident, so these queue for the owner.
      final blu = identifyBankConfidently(sender: '30001234', body: _bluBody);
      expect(blu.bank, BankId.blu);
      expect(blu.confident, isFalse);
      final melli = identifyBankConfidently(
        sender: '30005678',
        body: _melliBody,
      );
      expect(melli.bank, BankId.melli);
      expect(melli.confident, isFalse);
    });

    test('unique sender alias is confident even without body brand', () {
      final id = identifyBankConfidently(
        sender: 'BankMellat2',
        body: 'حساب 1111222233\nبرداشت 2,500,000\nمانده 7,500,000',
      );
      expect(id.bank, BankId.mellat);
      expect(id.confident, isTrue);
    });

    test('sender alias contained in a longer alias resolves specifically', () {
      // توسعه صادرات (Export Development) contains صادرات (Saderat):
      // the specific bank must win, not registry order.
      expect(identifyBank(sender: 'توسعه صادرات'), BankId.tosee_saderat);
      final id = identifyBankConfidently(sender: 'توسعه صادرات');
      expect(id.bank, BankId.tosee_saderat);
      expect(id.confident, isTrue);
    });

    test('sender naming two banks is ambiguous', () {
      final id = identifyBankConfidently(
        sender: 'MellatDima',
        body: _melliBody,
      );
      expect(id.confident, isFalse);
    });

    test('sender bank conflicting with body header is ambiguous', () {
      final id = identifyBankConfidently(
        sender: 'RefahBank2',
        body: 'بانک سپه\nواریز 1,000,000\nمانده 2,000,000',
      );
      expect(id.confident, isFalse);
    });

    test('counterparty-only brand mention is not confident', () {
      const body =
          'انتقال به بانک ملی انجام شد\n'
          'برداشت: -1,000,000\n'
          'حساب: ****9999\n'
          'مانده: 5,000,000';
      expect(identifyBank(sender: '30009999', body: body), BankId.melli);
      expect(
        identifyBankConfidently(sender: '30009999', body: body).confident,
        isFalse,
      );
    });

    test('source bank named in a transfer-in: body-only, not confident', () {
      final id = identifyBankConfidently(
        sender: '30001234',
        body:
            'بلوبانک\n'
            'واریز از بانک ملی به حساب شما\n'
            'مبلغ 1,000,000 ریال\n'
            'موجودی: 5,000,000 ریال',
      );
      expect(id.bank, BankId.blu);
      expect(id.confident, isFalse);
    });

    test('card BIN alone and bare-format inference are not confident', () {
      final bin = identifyBankConfidently(
        sender: '30009999',
        body: 'کارت 6037991234567890\nبرداشت 1,000,000\nمانده 5,000,000',
      );
      expect(bin.bank, BankId.melli);
      expect(bin.confident, isFalse);
      final bare = identifyBankConfidently(
        sender: '30009999',
        body: 'حساب 1111222233\nبرداشت 2,500,000\nمانده 7,500,000',
      );
      expect(bare.bank, BankId.mellat);
      expect(bare.confident, isFalse);
    });

    test('unknown bank is not confident', () {
      final id = identifyBankConfidently(
        sender: '30009999',
        body: 'برداشت: -1,000,000\nحساب: ****9999\nمانده: 5,000,000',
      );
      expect(id.bank, BankId.unknown);
      expect(id.confident, isFalse);
    });
  });

  group('same-bank sender auto-approval (R-094)', () {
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

    Future<void> approveBlu() async {
      await processor.process([_sms('BluBank', _bluBody)]);
      await senders.approve('BluBank');
    }

    Future<SmsSender> senderRow(String senderId) async =>
        (await db.select(db.smsSenders).get()).singleWhere(
          (s) => s.senderId == senderId,
        );

    test('new exact-alias Blu sender records at once, one account', () async {
      await approveBlu();
      final result = await processor.process([
        _sms(
          'Blu',
          _bluVariant('۵۰۰٬۰۰۰', '۱۲٬۰۰۰٬۰۰۰'),
          DateTime.utc(2026, 12, 25),
        ),
      ]);
      expect(result.recorded, 1);
      expect(result.pendingReview, 0);
      expect(result.newPendingSenders, 0);
      expect((await senderRow('Blu')).status, 'approved');
      expect(pendingSmsSenders.value, 0);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
      // Tail-less same-bank senders share the one account; the
      // balance is the latest bank-stated figure, not doubled.
      final accounts = await db.select(db.bankAccounts).get();
      expect(accounts, hasLength(1));
      expect(accounts.single.balanceRial, 12000000);
      // Silent-notification sender list includes the new sender.
      expect(await notifySenderIds(db), ['Blu', 'BluBank']);
    });

    test(
      'new exact-alias Melli sender records into the tail account',
      () async {
        await processor.process([_sms('BankMelli', _melliBody)]);
        await senders.approve('BankMelli');
        final result = await processor.process([
          _sms(
            'Melli',
            _melliBody
                .replaceAll('-2,000,000', '-500,000')
                .replaceAll('8,000,000', '7,500,000'),
            DateTime.utc(2026, 12, 25),
          ),
        ]);
        expect(result.recorded, 1);
        expect((await senderRow('Melli')).status, 'approved');
        expect(await db.select(db.bankAccounts).get(), hasLength(1));
        expect(await db.select(db.bankTransactions).get(), hasLength(2));
      },
    );

    test('no approved sender of that bank: still pending', () async {
      await processor.process([_sms('BankMelli', _melliBody)]);
      await senders.approve('BankMelli');
      final result = await processor.process([_sms('30001234', _bluBody)]);
      expect(result.recorded, 0);
      expect(result.pendingReview, 1);
      expect(result.newPendingSenders, 1);
      expect((await senderRow('30001234')).status, 'pending');
    });

    test('unknown-bank transaction still pending', () async {
      await approveBlu();
      final result = await processor.process([
        _sms(
          '30009999',
          'برداشت: -1,000,000\nحساب: ****9999\nمانده: 5,000,000\n1003-14:32',
        ),
      ]);
      expect(result.recorded, 0);
      expect(result.pendingReview, 1);
      expect((await senderRow('30009999')).status, 'pending');
    });

    test('ambiguous identification still pending', () async {
      await processor.process([
        _sms('RefahBank', 'بانک رفاه\nبرداشت 600,000\nمانده 5,000,000'),
      ]);
      await senders.approve('RefahBank');
      // Sender says Refah, body header says Sepah: ambiguous.
      final result = await processor.process([
        _sms(
          'RefahBank2',
          'بانک سپه\nواریز 1,000,000\nمانده 2,000,000',
          DateTime.utc(2026, 12, 25),
        ),
      ]);
      expect(result.recorded, 0);
      expect(result.pendingReview, 1);
      expect((await senderRow('RefahBank2')).status, 'pending');
    });

    test('a rejected sender of the same bank blocks auto-approval', () async {
      await approveBlu();
      await processor.process([
        _sms('BluPromo', _bluVariant('۱۰۰٬۰۰۰', '۱۲٬۴۰۰٬۰۰۰')),
      ]);
      // BluPromo is not an exact alias, so it waits pending
      // (L-01); rejecting it is the owner saying this bank's new
      // senders are not trusted.
      await senders.reject('BluPromo');
      final result = await processor.process([
        _sms(
          'Blu',
          _bluVariant('۵۰۰٬۰۰۰', '۱۲٬۰۰۰٬۰۰۰'),
          DateTime.utc(2026, 12, 26),
        ),
      ]);
      expect(result.recorded, 0);
      expect(result.pendingReview, 1);
      expect((await senderRow('Blu')).status, 'pending');
    });

    test('revoking an auto-approved sender stops it and its bank', () async {
      await approveBlu();
      await processor.process([
        _sms('Blu', _bluVariant('۵۰۰٬۰۰۰', '۱۲٬۰۰۰٬۰۰۰')),
      ]);
      expect((await senderRow('Blu')).status, 'approved');
      await senders.revoke('Blu');
      expect((await senderRow('Blu')).status, 'rejected');
      final again = await processor.process([
        _sms(
          'Blu',
          _bluVariant('۲۰۰٬۰۰۰', '۱۱٬۸۰۰٬۰۰۰'),
          DateTime.utc(2026, 12, 27),
        ),
      ]);
      expect(again.rejected, 1);
      expect(again.recorded, 0);
      // Another new Blu sender no longer auto-approves either.
      final other = await processor.process([
        _sms(
          'بلوبانک',
          _bluVariant('۱۰۰٬۰۰۰', '۱۱٬۷۰۰٬۰۰۰'),
          DateTime.utc(2026, 12, 28),
        ),
      ]);
      expect(other.pendingReview, 1);
      expect((await senderRow('بلوبانک')).status, 'pending');
      // History stays: the two recorded transactions are untouched.
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });

    test(
      'non-transaction first SMS waits; transaction then auto-approves',
      () async {
        await approveBlu();
        final welcome = await processor.process([
          _sms('Blu', 'بلوبانک\nبه بلوبانک خوش آمدید'),
        ]);
        expect(welcome.recorded, 0);
        expect((await senderRow('Blu')).status, 'pending');
        final tx = await processor.process([
          _sms(
            'Blu',
            _bluVariant('۵۰۰٬۰۰۰', '۱۲٬۰۰۰٬۰۰۰'),
            DateTime.utc(2026, 12, 25),
          ),
        ]);
        expect(tx.recorded, 1);
        expect((await senderRow('Blu')).status, 'approved');
        expect(pendingSmsSenders.value, 0);
      },
    );

    test(
      'existing pending resolves on its next confident SMS, held too',
      () async {
        // Pending first (no approved Blu yet), then sibling approved.
        await processor.process([_sms('Blu', _bluBody)]);
        await processor.process([
          _sms(
            'BluBank',
            _bluVariant('۱۰۰٬۰۰۰', '۱۲٬۴۰۰٬۰۰۰'),
            DateTime.utc(2026, 12, 25),
          ),
        ]);
        await senders.approve('BluBank');
        expect((await senderRow('Blu')).status, 'pending');
        final result = await processor.process([
          _sms(
            'Blu',
            _bluVariant('۵۰۰٬۰۰۰', '۱۱٬۹۰۰٬۰۰۰'),
            DateTime.utc(2026, 12, 26),
          ),
        ]);
        // Held item + current item both recorded, exactly once.
        expect(result.recorded, 2);
        expect((await senderRow('Blu')).status, 'approved');
        expect(await db.select(db.bankTransactions).get(), hasLength(3));
        final dup = await processor.process([
          _sms(
            'Blu',
            _bluVariant('۵۰۰٬۰۰۰', '۱۱٬۹۰۰٬۰۰۰'),
            DateTime.utc(2026, 12, 26),
          ),
        ]);
        expect(dup.duplicates, 1);
        expect(await db.select(db.bankTransactions).get(), hasLength(3));
      },
    );

    test('update sweep resolves existing pending, no duplicates', () async {
      await processor.process([_sms('Blu', _bluBody)]);
      await processor.process([
        _sms(
          'BluBank',
          _bluVariant('۱۰۰٬۰۰۰', '۱۲٬۴۰۰٬۰۰۰'),
          DateTime.utc(2026, 12, 25),
        ),
      ]);
      await senders.approve('BluBank');
      final resolved = await senders.resolvePendingSameBankSendersOnce();
      expect(resolved, 1);
      expect((await senderRow('Blu')).status, 'approved');
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
      expect(await db.select(db.bankAccounts).get(), hasLength(1));
      expect(pendingSmsSenders.value, 0);
      // One-time: a second run changes nothing, and re-scanning
      // the same SMS is a fingerprint duplicate, not a new record.
      expect(await senders.resolvePendingSameBankSendersOnce(), 0);
      final dup = await processor.process([_sms('Blu', _bluBody)]);
      expect(dup.duplicates, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });

    test('update sweep respects rejected and unknown guards', () async {
      await processor.process([_sms('Blu', _bluBody)]);
      await approveBlu();
      await processor.process([
        _sms(
          'BluPromo',
          _bluVariant('۱۰۰٬۰۰۰', '۱۲٬۴۰۰٬۰۰۰'),
          DateTime.utc(2026, 12, 25),
        ),
      ]);
      await senders.reject('BluPromo');
      // Unknown-bank pending sender is never swept in.
      await processor.process([
        _sms(
          '30009999',
          'برداشت: -1,000,000\nحساب: ****9999\nمانده: 5,000,000',
        ),
      ]);
      expect(await senders.resolvePendingSameBankSendersOnce(), 0);
      expect((await senderRow('Blu')).status, 'pending');
      expect((await senderRow('30009999')).status, 'pending');
      // Only the approved BluBank item; BluPromo never recorded
      // and the sweep added nothing.
      expect(await db.select(db.bankTransactions).get(), hasLength(1));
    });

    test('update sweep does not rerun after owner restores a sender', () async {
      await processor.process([_sms('Blu', _bluBody)]);
      await approveBlu();
      expect(await senders.resolvePendingSameBankSendersOnce(), 1);
      await senders.revoke('Blu');
      await senders.restore('Blu');
      expect((await senderRow('Blu')).status, 'pending');
      expect(await senders.resolvePendingSameBankSendersOnce(), 0);
      expect((await senderRow('Blu')).status, 'pending');
    });

    test('import auto-approves new same-bank sender', () async {
      await approveBlu();
      final now = DateTime(2026, 12, 27, 12);
      final result = await SmsImportService(
        db,
        _FakeInbox([
          _sms(
            'Blu',
            _bluVariant('۵۰۰٬۰۰۰', '۱۲٬۰۰۰٬۰۰۰'),
            DateTime(2026, 12, 26),
          ),
        ]),
      ).run(now: now);
      expect(result.imported, 1);
      expect(result.newPendingSenders, 0);
      expect(result.pendingItems, 0);
      expect((await senderRow('Blu')).status, 'approved');
    });

    test(
      'import re-scan resolves existing pending from raw evidence',
      () async {
        await processor.process([_sms('Blu', _bluBody)]);
        await approveBlu();
        expect((await senderRow('Blu')).status, 'pending');
        final result = await SmsImportService(
          db,
          _FakeInbox([_sms('Blu', _bluBody, DateTime(2026, 12, 24, 11))]),
        ).run(now: DateTime(2026, 12, 27, 12));
        expect(result.duplicates, 1);
        expect(result.imported, 1);
        expect((await senderRow('Blu')).status, 'approved');
        expect(await db.select(db.bankTransactions).get(), hasLength(2));
      },
    );
  });
}
