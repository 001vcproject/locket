/// Sender approval flow (step 5.3, R-010/R-021).
///
/// Trust rule (Accounting PRD section 7): an amount is trusted only
/// when the sender ID is known AND the owner approved that sender.
/// A bank-shaped SMS from an unknown sender queues for review and
/// never creates a transaction; a rejected sender's messages are
/// held in the separate rejected section, silently, until the
/// owner reconsiders. Approving converts the sender's held
/// transaction items into recorded transactions (minimal
/// accounts/transactions schema; accounts screen is step 5.6,
/// reconciliation step 5.5, categories step 5.7).
///
/// Same-bank auto-approval (R-094, hardened by audit L-01): banks
/// send from several sender IDs, so a new (or still-pending)
/// sender whose ID exactly names the same bank as an
/// already-approved sender, on a bank-like transaction SMS, is
/// approved without blocking its transactions -- but only with
/// corroboration: the message's account tail must match an
/// account that bank already has, or (tail-less banks like Blu)
/// the sender ID must be exactly a bank alias and a tail-less
/// account of that bank must exist. A copied bank header in the
/// body, a substring sender match, or a numeric sender ID never
/// auto-approves; those queue for the owner. Any rejected sender
/// of that bank disables auto-approval for the bank, and revoking
/// an auto-approved sender lands it in the rejected section like
/// any other approval, which also stops later auto-approvals.
///
/// Privacy: only parsed fields and the masked tail ever persist
/// (R-047); raw SMS and OTP codes have nowhere to live (R-030).
library;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/sample_state.dart';
import '../../core/settings.dart';
import 'banks.dart';
import 'otp_merchant.dart';
import 'reconciliation.dart';
import 'sms_parser.dart';
import 'transactions.dart';

enum SenderStatus { pending, approved, rejected }

SenderStatus senderStatusOf(String value) => switch (value) {
  'approved' => SenderStatus.approved,
  'rejected' => SenderStatus.rejected,
  _ => SenderStatus.pending,
};

/// Persian bank display names for the parser's bank guess; the
/// registry (step 5.6, R-052) is the single source.
String bankDisplayName(String bank) => bankInfoOf(bank).name;

/// One sender row plus its held-item preview for the review screen.
/// The preview is parsed fields only: signed amount in exact Rial
/// and the masked tail, never raw SMS text.
class SenderReview {
  const SenderReview({
    required this.sender,
    required this.heldCount,
    this.previewAmountRial,
    this.previewTail,
    this.lastBalanceRial,
    this.lastBalanceAt,
    this.latestAt,
    this.transactionCount = 0,
  });

  final SmsSender sender;
  final int heldCount;

  /// Signed latest transaction amount, exact Rial.
  final int? previewAmountRial;
  final String? previewTail;

  /// Latest known balance (R-082) so the owner can tell which
  /// bank/account a detected sender is before approving it.
  final int? lastBalanceRial;
  final DateTime? lastBalanceAt;
  final DateTime? latestAt;
  final int transactionCount;
}

class SenderApprovalService {
  SenderApprovalService(this._db);

  final LocketDatabase _db;

  /// Registers (or refreshes) a sender seen in a drained SMS and
  /// returns its current status, whether it was newly discovered
  /// (step 5.4 import counts) and how many held items same-bank
  /// auto-approval converted (R-094). New senders start pending
  /// unless [confidentBank] and [bankLikeTransaction] identify
  /// them as the same bank as an already-approved sender (and no
  /// sender of that bank is rejected); the bank guess only
  /// improves while still pending, so an owner's approved/rejected
  /// decision is never relabelled silently.
  Future<({SenderStatus status, bool isNew, int autoConverted})> noteSeen({
    required String senderId,
    required BankId bankGuess,
    required DateTime seenAt,
    bool confidentBank = false,
    bool bankLikeTransaction = false,
    String? accountTail,
  }) async {
    final existing = await _senderRow(senderId);
    final now = DateTime.now().toUtc();
    if (existing == null) {
      await _db
          .into(_db.smsSenders)
          .insert(
            SmsSendersCompanion.insert(
              id: 'sender:$senderId',
              createdAt: now,
              updatedAt: now,
              senderId: senderId,
              bank: bankGuess.name,
              status: SenderStatus.pending.name,
              firstSeenAt: seenAt.toUtc(),
              lastSeenAt: seenAt.toUtc(),
              messageCount: const Value(1),
            ),
          );
      final auto = await maybeAutoApprovePending(
        senderId: senderId,
        bank: bankGuess,
        confidentBank: confidentBank,
        bankLikeTransaction: bankLikeTransaction,
        accountTail: accountTail,
      );
      await refreshBadge();
      return (
        status: auto.autoApproved
            ? SenderStatus.approved
            : SenderStatus.pending,
        isNew: true,
        autoConverted: auto.converted,
      );
    }
    final status = senderStatusOf(existing.status);
    await (_db.update(
      _db.smsSenders,
    )..where((t) => t.id.equals(existing.id))).write(
      SmsSendersCompanion(
        bank:
            status == SenderStatus.pending &&
                existing.bank == BankId.unknown.name &&
                bankGuess != BankId.unknown
            ? Value(bankGuess.name)
            : const Value.absent(),
        lastSeenAt: Value(
          seenAt.toUtc().isAfter(existing.lastSeenAt)
              ? seenAt.toUtc()
              : existing.lastSeenAt,
        ),
        messageCount: Value(existing.messageCount + 1),
        updatedAt: Value(now),
      ),
    );
    if (status == SenderStatus.pending) {
      final auto = await maybeAutoApprovePending(
        senderId: senderId,
        bank: bankGuess,
        confidentBank: confidentBank,
        bankLikeTransaction: bankLikeTransaction,
        accountTail: accountTail,
      );
      if (auto.autoApproved) {
        await refreshBadge();
        return (
          status: SenderStatus.approved,
          isNew: false,
          autoConverted: auto.converted,
        );
      }
    }
    return (status: status, isNew: false, autoConverted: 0);
  }

  /// Same-bank auto-approval (R-094), the exact rule: a pending
  /// sender is approved without owner action only when the current
  /// SMS confidently identifies its bank from the sender ID
  /// itself ([confidentBank], see identifyBankConfidently) and is
  /// a bank-like transaction ([bankLikeTransaction]), that bank
  /// is known and matches the sender's stored bank (or fills an
  /// unknown one), another sender of the same bank is already
  /// approved, no sender of that bank is rejected, AND the
  /// message is corroborated (audit L-01, [_corroborated]): its
  /// [accountTail] matches an existing account of that bank, or
  /// it carries no tail, the sender ID is exactly a bank alias
  /// and a tail-less account of that bank exists (Blu). Held
  /// items convert through the normal approval path, so
  /// fingerprint dedupe keeps recording exactly-once. Anything
  /// else leaves the sender pending for the owner.
  Future<({bool autoApproved, int converted})> maybeAutoApprovePending({
    required String senderId,
    required BankId bank,
    required bool confidentBank,
    required bool bankLikeTransaction,
    String? accountTail,
  }) async {
    const no = (autoApproved: false, converted: 0);
    // Audit C2: a personal mobile number never auto-approves,
    // however bank-like the body reads (fake-deposit SMS).
    if (isPersonalMobileSender(senderId)) return no;
    if (!confidentBank || !bankLikeTransaction || bank == BankId.unknown) {
      return no;
    }
    final row = await _senderRow(senderId);
    if (row == null || senderStatusOf(row.status) != SenderStatus.pending) {
      return no;
    }
    // A stored bank that disagrees with the confident reading is
    // ambiguous history; the owner decides, not the sweep.
    if (row.bank != BankId.unknown.name && row.bank != bank.name) return no;
    if (!await _autoApprovalAllowed(bank.name, exceptSenderId: senderId)) {
      return no;
    }
    if (!await _corroborated(
      senderId: senderId,
      bank: bank,
      accountTail: accountTail,
    )) {
      return no;
    }
    if (row.bank == BankId.unknown.name) {
      await (_db.update(
        _db.smsSenders,
      )..where((t) => t.id.equals(row.id))).write(
        SmsSendersCompanion(
          bank: Value(bank.name),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    }
    final converted = await approve(senderId);
    return (autoApproved: true, converted: converted);
  }

  /// Whether [bank] may auto-approve another sender: at least one
  /// other sender of the bank is approved and none is rejected.
  Future<bool> _autoApprovalAllowed(
    String bank, {
    required String exceptSenderId,
  }) async {
    final siblings = await (_db.select(
      _db.smsSenders,
    )..where((t) => t.bank.equals(bank))).get();
    var hasApproved = false;
    for (final sibling in siblings) {
      if (sibling.senderId == exceptSenderId) continue;
      switch (senderStatusOf(sibling.status)) {
        case SenderStatus.approved:
          hasApproved = true;
        case SenderStatus.rejected:
          return false;
        case SenderStatus.pending:
          break;
      }
    }
    return hasApproved;
  }

  /// Audit L-01 corroboration for auto-approval. With a tail:
  /// an existing (not deleted) account of this bank must carry
  /// exactly that tail, so a new sender for a different account
  /// of the same bank still waits for the owner. Without a tail
  /// (Blu's template has none): the sender ID must be exactly a
  /// bank alias (`blu`, `BluBank` -- not `BluPromo`) and the bank
  /// must already have a tail-less account, i.e. the approved
  /// sibling's account this message would land in. A tail-less
  /// message for a bank whose accounts all carry tails is not
  /// corroborated and stays manual.
  Future<bool> _corroborated({
    required String senderId,
    required BankId bank,
    required String? accountTail,
  }) async {
    if (accountTail != null) {
      final matches =
          await (_db.select(_db.bankAccounts)..where(
                (t) =>
                    t.bank.equals(bank.name) &
                    t.accountTail.equals(accountTail) &
                    t.deletedAt.isNull(),
              ))
              .get();
      return matches.isNotEmpty;
    }
    if (!senderIsExactBankAlias(senderId, bank)) return false;
    final tailLess =
        await (_db.select(_db.bankAccounts)..where(
              (t) =>
                  t.bank.equals(bank.name) &
                  t.accountTail.isNull() &
                  t.deletedAt.isNull(),
            ))
            .get();
    return tailLess.isNotEmpty;
  }

  /// One-time update sweep (R-094): pending senders that were
  /// already waiting when this rule shipped resolve without owner
  /// action when their stored bank is known, another sender of
  /// that bank is approved, no sender of that bank is rejected,
  /// and a held item is a valid bank-like transaction of that same
  /// bank (amount + direction + balance or masked tail). Audit
  /// L-01 applies here too: the sender ID itself must exactly
  /// name that bank (a numeric/substring sender whose stored
  /// bank came from a copied body header is not swept in) and a
  /// held item must be corroborated by tail / exact alias. The
  /// raw SMS is gone by design (R-047), so the stored parsed
  /// fields are the evidence; the appMeta flag makes this run exactly
  /// once, so a sender the owner later restores to pending is
  /// never swept back in. Returns how many senders resolved.
  /// Held items convert through [approve], so no duplicates.
  Future<int> resolvePendingSameBankSendersOnce() async {
    const key = 'same_bank_sender_auto_approval_v1';
    final done = await (_db.select(
      _db.appMeta,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    if (done != null) return 0;
    var resolved = 0;
    final pending = await (_db.select(
      _db.smsSenders,
    )..where((t) => t.status.equals(SenderStatus.pending.name))).get();
    for (final sender in pending) {
      if (sender.bank == BankId.unknown.name) continue;
      if (isPersonalMobileSender(sender.senderId)) continue;
      if (!await _autoApprovalAllowed(
        sender.bank,
        exceptSenderId: sender.senderId,
      )) {
        continue;
      }
      final held =
          await (_db.select(_db.smsInboxItems)..where(
                (t) =>
                    t.sender.equals(sender.senderId) &
                    t.status.equals('pendingReview') &
                    t.bank.equals(sender.bank) &
                    t.kind.equals(SmsKind.transaction.name),
              ))
              .get();
      final bank = BankId.values.firstWhere(
        (b) => b.name == sender.bank,
        orElse: () => BankId.unknown,
      );
      final identification = identifyBankConfidently(sender: sender.senderId);
      if (!identification.confident || identification.bank != bank) continue;
      var valid = false;
      for (final item in held) {
        if (item.direction == null ||
            item.amountRial == null ||
            (item.balanceRial == null && item.accountTail == null)) {
          continue;
        }
        if (await _corroborated(
          senderId: sender.senderId,
          bank: bank,
          accountTail: item.accountTail,
        )) {
          valid = true;
          break;
        }
      }
      if (!valid) continue;
      await approve(sender.senderId);
      resolved++;
    }
    await _db
        .into(_db.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: key,
            value: 'done',
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    await refreshBadge();
    return resolved;
  }

  /// Approves a sender (from pending or from the rejected section,
  /// R-021) and converts its held transaction items into recorded
  /// transactions. Unparsed items stay in review. Returns how many
  /// transactions were recorded.
  Future<int> approve(String senderId) async {
    // Audit L-04: approval + held conversions are one transaction,
    // so a crash/failure mid-conversion cannot leave an approved
    // sender whose held items were half-converted (or the reverse).
    // Enrichment/reconciliation below are recomputable and stay
    // outside; they rerun on the next drain/approval.
    final converted = await _db.transaction(() async {
      await _setStatus(senderId, SenderStatus.approved);
      final held =
          await (_db.select(_db.smsInboxItems)..where(
                (t) =>
                    t.sender.equals(senderId) &
                    t.status.isIn(['pendingReview', 'rejected']),
              ))
              .get();
      var count = 0;
      for (final item in held) {
        if (await _convert(item)) count++;
      }
      return count;
    });
    await refreshBadge();
    if (converted > 0) {
      // Held OTP hints may name the just-converted purchases
      // (step 5.9, R-030).
      await OtpMerchantService(_db).enrich();
      // Approving converts held history: reconcile it in full
      // (R-042), queueing any discrepancy for owner review, then
      // mark internal-transfer pairs across own accounts (R-025).
      await ReconciliationService(_db).reconcileAll(fullHistory: true);
      await TransactionsService(_db)
          .detectInternalTransfers(enabled: transferDetectSetting.value);
    }
    return converted;
  }

  /// Rejects a sender: held items move to the rejected section and
  /// future messages are held there silently. Already-recorded
  /// transactions are history and stay untouched.
  Future<void> reject(String senderId) async {
    await _setStatus(senderId, SenderStatus.rejected);
    await (_db.update(_db.smsInboxItems)..where(
          (t) => t.sender.equals(senderId) & t.status.equals('pendingReview'),
        ))
        .write(
          SmsInboxItemsCompanion(
            status: const Value('rejected'),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
    await refreshBadge();
  }

  /// Revokes an approval: tracking stops and the sender lands in
  /// the rejected section, where it can be approved again later
  /// (it is not re-proposed in the main flow, PRD 5.1).
  Future<void> revoke(String senderId) => reject(senderId);

  /// Restores a rejected sender to pending so it is proposed again
  /// for a fresh decision; its held items return to pending review.
  Future<void> restore(String senderId) async {
    await _setStatus(senderId, SenderStatus.pending);
    await (_db.update(_db.smsInboxItems)..where(
          (t) => t.sender.equals(senderId) & t.status.equals('rejected'),
        ))
        .write(
          SmsInboxItemsCompanion(
            status: const Value('pendingReview'),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
    await refreshBadge();
  }

  /// Records one parsed transaction item from an approved sender.
  /// Returns false when the item is not a convertible transaction
  /// (unparsed / OTP / missing amount), leaving it in review.
  /// Idempotent on the SMS fingerprint (R-043).
  Future<bool> recordTransaction(SmsInboxItem item) => _convert(item);

  /// One conversion is atomic (audit L-04): account creation,
  /// transaction insert, balance update and the inbox status
  /// land together or not at all. Drift nests this as a savepoint
  /// inside approve()/process() transactions.
  Future<bool> _convert(SmsInboxItem item) =>
      _db.transaction(() => _convertInTransaction(item));

  Future<bool> _convertInTransaction(SmsInboxItem item) async {
    if (item.kind != SmsKind.transaction.name ||
        item.direction == null ||
        item.amountRial == null) {
      return false;
    }
    final now = DateTime.now().toUtc();
    final accountId = await _accountFor(item, now);
    await _db
        .into(_db.bankTransactions)
        .insert(
          BankTransactionsCompanion.insert(
            id: 'tx:${item.fingerprint}',
            createdAt: now,
            updatedAt: now,
            accountId: accountId,
            senderId: item.sender,
            fingerprint: item.fingerprint,
            direction: item.direction!,
            amountRial: item.amountRial!,
            balanceRial: Value(item.balanceRial),
            feeRial: Value(item.feeRial),
            typeHint: Value(item.typeHint),
            merchant: Value(item.merchant),
            description: Value(item.description),
            // Arrival time; the in-text stamp rides along for
            // balance-chain ordering (step 5.5, R-042).
            occurredAt: item.receivedAt,
            inTextAt: Value(item.inTextAt),
            channel: Value(item.channel),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    if (item.balanceRial != null) {
      final account = await (_db.select(
        _db.bankAccounts,
      )..where((t) => t.id.equals(accountId))).getSingle();
      if (account.lastBalanceAt == null ||
          !item.receivedAt.isBefore(account.lastBalanceAt!)) {
        await (_db.update(
          _db.bankAccounts,
        )..where((t) => t.id.equals(accountId))).write(
          BankAccountsCompanion(
            balanceRial: Value(item.balanceRial),
            lastBalanceAt: Value(item.receivedAt),
            updatedAt: Value(now),
          ),
        );
      }
    }
    await (_db.update(
      _db.smsInboxItems,
    )..where((t) => t.id.equals(item.id))).write(
      SmsInboxItemsCompanion(
        status: const Value('converted'),
        updatedAt: Value(now),
      ),
    );
    return true;
  }

  Future<String> _accountFor(SmsInboxItem item, DateTime now) => accountIdFor(
    bank: item.bank,
    tail: item.accountTail,
    sender: item.sender,
    now: now,
  );

  /// Deterministic account identity: bank + masked tail, or bank +
  /// sender when messages carry no tail (Blu, PRD Appendix A.1).
  /// Multi-sender banks (R-094): a tail-less message from another
  /// sender of a bank that has exactly one tail-less account is
  /// that same account, so it routes there instead of splitting
  /// the balance across sender-scoped duplicates. With several
  /// tail-less accounts the sender's own account wins, and a new
  /// sender starts its own rather than guessing.
  Future<String> accountIdFor({
    required String bank,
    required String? tail,
    required String sender,
    required DateTime now,
  }) async {
    if (tail == null) {
      final tailLess =
          await (_db.select(_db.bankAccounts)..where(
                (t) =>
                    t.bank.equals(bank) &
                    t.accountTail.isNull() &
                    t.deletedAt.isNull(),
              ))
              .get();
      if (tailLess.length == 1) return tailLess.single.id;
      for (final account in tailLess) {
        if (account.senderId == sender) return account.id;
      }
    }
    final id = tail != null
        ? 'account:$bank:$tail'
        : 'account:$bank:sender:$sender';
    await _db
        .into(_db.bankAccounts)
        .insert(
          BankAccountsCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            bank: bank,
            accountTail: Value(tail),
            senderId: Value(sender),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    // R-097 M23: a soft-deleted account with this deterministic
    // id (merged away earlier) resurrects when a new message
    // routes here, instead of collecting invisible transactions.
    await (_db.update(
      _db.bankAccounts,
    )..where((t) => t.id.equals(id) & t.deletedAt.isNotNull())).write(
      BankAccountsCompanion(
        deletedAt: const Value(null),
        bank: Value(bank),
        updatedAt: Value(now),
      ),
    );
    // Backfill the sender link on accounts created before schema
    // v6 (step 5.6); never overwrite an existing link.
    await (_db.update(_db.bankAccounts)
          ..where((t) => t.id.equals(id) & t.senderId.isNull()))
        .write(BankAccountsCompanion(senderId: Value(sender)));
    return id;
  }

  /// R-084 repair: a message first parsed as unknown-bank (Blu's
  /// standalone brand word was not recognized) is now identified.
  /// Relabel its inbox item and sender, move its transaction to
  /// the correct bank account (creating it, preserving the old
  /// account's owner settings), and remove the emptied unknown
  /// account. No duplicates: the transaction row itself moves.
  Future<void> relabelIdentified(
    SmsInboxItem item, {
    required BankId bank,
    required String? tail,
  }) async {
    // Audit L-04: the relabel/move is one transaction; only the
    // recomputable reconciliation runs after it commits.
    final newId = await _db.transaction(
      () => _relabelInTransaction(item, bank: bank, tail: tail),
    );
    if (newId != null) {
      await ReconciliationService(_db)
          .reconcileAccount(newId, fullHistory: true);
    }
  }

  /// Returns the merged account id when a transaction moved.
  Future<String?> _relabelInTransaction(
    SmsInboxItem item, {
    required BankId bank,
    required String? tail,
  }) async {
    if (bank == BankId.unknown || item.bank != BankId.unknown.name) {
      return null;
    }
    final now = DateTime.now().toUtc();
    await (_db.update(
      _db.smsInboxItems,
    )..where((t) => t.id.equals(item.id))).write(
      SmsInboxItemsCompanion(
        bank: Value(bank.name),
        accountTail: Value(tail ?? item.accountTail),
        updatedAt: Value(now),
      ),
    );
    await (_db.update(_db.smsSenders)..where(
          (t) =>
              t.senderId.equals(item.sender) &
              t.bank.equals(BankId.unknown.name),
        ))
        .write(
          SmsSendersCompanion(bank: Value(bank.name), updatedAt: Value(now)),
        );
    final tx = await (_db.select(
      _db.bankTransactions,
    )..where((t) => t.fingerprint.equals(item.fingerprint))).getSingleOrNull();
    if (tx == null) return null;
    final oldAccount = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.id.equals(tx.accountId))).getSingleOrNull();
    if (oldAccount == null || oldAccount.bank != BankId.unknown.name) {
      return null;
    }
    final newId = await accountIdFor(
      bank: bank.name,
      tail: tail ?? item.accountTail ?? oldAccount.accountTail,
      sender: item.sender,
      now: now,
    );
    if (newId == oldAccount.id) return null;
    // Preserve owner card settings on the merged account.
    await (_db.update(
      _db.bankAccounts,
    )..where((t) => t.id.equals(newId))).write(
      BankAccountsCompanion(
        displayName: Value(oldAccount.displayName),
        hidden: Value(oldAccount.hidden),
        countedInTotal: Value(oldAccount.countedInTotal),
        notifyTransactions: Value(oldAccount.notifyTransactions),
        updatedAt: Value(now),
      ),
    );
    await (_db.update(
      _db.bankTransactions,
    )..where((t) => t.accountId.equals(oldAccount.id))).write(
      BankTransactionsCompanion(accountId: Value(newId), updatedAt: Value(now)),
    );
    // R-097 M23: soft-delete the emptied account (sync
    // tombstone row, settings preserved) instead of hard delete.
    await (_db.update(
      _db.bankAccounts,
    )..where((t) => t.id.equals(oldAccount.id))).write(
      BankAccountsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    return newId;
  }

  /// Senders grouped for the review screen, newest activity first,
  /// each with held-item count and a parsed preview of the latest
  /// held transaction.
  Future<Map<SenderStatus, List<SenderReview>>> review() async {
    final senders = await (_db.select(
      _db.smsSenders,
    )..orderBy([(t) => OrderingTerm.desc(t.lastSeenAt)])).get();
    final result = <SenderStatus, List<SenderReview>>{
      for (final status in SenderStatus.values) status: [],
    };
    for (final sender in senders) {
      final all =
          await (_db.select(_db.smsInboxItems)
                ..where((t) => t.sender.equals(sender.senderId))
                ..orderBy([(t) => OrderingTerm.desc(t.receivedAt)]))
              .get();
      final held = [
        for (final item in all)
          if (item.status == 'pendingReview' || item.status == 'rejected') item,
      ];
      SmsInboxItem? preview;
      for (final item in all) {
        if (item.kind == SmsKind.transaction.name &&
            item.amountRial != null &&
            item.direction != null) {
          preview = item;
          break;
        }
      }
      result[senderStatusOf(sender.status)]!.add(
        SenderReview(
          sender: sender,
          heldCount: held.length,
          previewAmountRial: preview == null
              ? null
              : (preview.direction == TxDirection.credit.name
                    ? preview.amountRial
                    : -preview.amountRial!),
          previewTail:
              preview?.accountTail ??
              all.where((i) => i.accountTail != null).firstOrNull?.accountTail,
          lastBalanceRial: all
              .where((i) => i.balanceRial != null)
              .firstOrNull
              ?.balanceRial,
          lastBalanceAt: all
              .where((i) => i.balanceRial != null)
              .firstOrNull
              ?.receivedAt,
          latestAt: all.firstOrNull?.receivedAt ?? sender.lastSeenAt,
          transactionCount: all
              .where((i) => i.kind == SmsKind.transaction.name)
              .length,
        ),
      );
    }
    return result;
  }

  Future<int> pendingCount() async {
    final rows =
        await (_db.select(_db.smsSenders)..where(
              (t) =>
                  t.status.equals(SenderStatus.pending.name) &
                  t.deletedAt.isNull(),
            ))
            .get();
    return rows.length;
  }

  /// Keeps the shared badge notifier honest (Home/More/Settings).
  Future<void> refreshBadge() async {
    pendingSmsSenders.value = await pendingCount();
  }

  Future<SmsSender?> _senderRow(String senderId) => (_db.select(
    _db.smsSenders,
  )..where((t) => t.senderId.equals(senderId))).getSingleOrNull();

  Future<void> _setStatus(String senderId, SenderStatus status) async {
    await (_db.update(
      _db.smsSenders,
    )..where((t) => t.senderId.equals(senderId))).write(
      SmsSendersCompanion(
        status: Value(status.name),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }
}
