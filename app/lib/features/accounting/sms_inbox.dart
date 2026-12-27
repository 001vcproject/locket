/// Background SMS inbox (step 5.2, R-028/R-043/R-047/R-049).
///
/// Android reality: a bank SMS can arrive while the app is locked or
/// killed, when the encrypted database key is unavailable. The
/// native receiver therefore encrypts the raw message with an
/// Android Keystore key (AES-256-GCM, never auth-bound, separate
/// from the PIN/biometric slots) into an on-device inbox file and
/// posts a silent, amount-free notification. Raw SMS text is never
/// stored in plaintext and never leaves the phone (R-047).
///
/// After the next unlock, [SmsInboxProcessor] drains the inbox:
/// each message is parsed by the step 5.1 parser and routed by the
/// sender registry (step 5.3): approved senders record
/// transactions, unknown senders queue for approval and never
/// create a transaction (R-010/R-021), rejected senders are held
/// in the separate rejected section. The raw body is discarded
/// after parsing; only parsed fields, the masked tail and a
/// one-way fingerprint (R-043 dedupe) persist. OTP codes have no
/// field to live in (R-030).
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../notebook/transaction_linking.dart';
import 'otp_merchant.dart';
import 'reconciliation.dart';
import 'sender_approval.dart';
import 'sms_parser.dart';
import 'transactions.dart';

/// One raw SMS as delivered by the platform (already assembled
/// from multipart segments). Lives in memory / the encrypted
/// background inbox only; never persisted as-is.
class RawSms {
  const RawSms({
    required this.sender,
    required this.body,
    required this.receivedAt,
    this.inboxId,
  });

  final String sender;
  final String body;
  final DateTime receivedAt;

  /// Native background-inbox file id (audit M9 two-phase drain):
  /// the file is deleted only after Dart acks successful
  /// processing, so a crash mid-process redelivers instead of
  /// losing the message. Null for import/catch-up reads.
  final String? inboxId;

  Map<String, Object?> toJson() => {
    'sender': sender,
    'body': body,
    'receivedAt': receivedAt.toUtc().millisecondsSinceEpoch,
  };

  factory RawSms.fromJson(Map<String, Object?> json) => RawSms(
    sender: json['sender'] as String? ?? '',
    body: json['body'] as String? ?? '',
    inboxId: json['id'] as String?,
    receivedAt: DateTime.fromMillisecondsSinceEpoch(
      (json['receivedAt'] as num?)?.toInt() ?? 0,
      isUtc: true,
    ),
  );
}

/// One segment of a multipart SMS as Android delivers it.
class SmsSegment {
  const SmsSegment({
    required this.sender,
    required this.body,
    required this.receivedAt,
  });

  final String sender;
  final String body;
  final DateTime receivedAt;
}

/// Assembles multipart segments: consecutive segments from the same
/// sender concatenate in arrival order into one message stamped
/// with the first segment's time. A sender change starts a new
/// message. Empty segments are dropped.
List<RawSms> assembleMultipart(List<SmsSegment> segments) {
  final result = <RawSms>[];
  String? sender;
  DateTime? receivedAt;
  final body = StringBuffer();

  void flush() {
    if (sender != null && body.isNotEmpty) {
      result.add(
        RawSms(sender: sender, body: body.toString(), receivedAt: receivedAt!),
      );
    }
    body.clear();
  }

  for (final segment in segments) {
    if (segment.body.isEmpty) continue;
    if (sender != null && segment.sender != sender) flush();
    if (body.isEmpty) {
      sender = segment.sender;
      receivedAt = segment.receivedAt;
    }
    body.write(segment.body);
  }
  flush();
  return result;
}

Future<String> _sha256Hex(String input) async {
  final hash = await Sha256().hash(utf8.encode(input));
  return hash.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

/// Tehran calendar day of [instant], `yyyy-mm-dd`.
String _tehranDay(DateTime instant) {
  final local = instant.toUtc().add(tehranOffset);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// True when [sms] parses as a transaction carrying neither an
/// in-text stamp nor a balance: nothing inside the body tells two
/// identical movements apart (audit L-24).
bool _isUnstampedBalanceless(RawSms sms) {
  final parsed = parseBankSms(sms.body, sender: sms.sender);
  return parsed.kind == SmsKind.transaction &&
      parsed.occurredAt == null &&
      parsed.balanceRial == null;
}

/// Stable one-way fingerprint for dedupe (R-043): sender + body.
/// Arrival time is deliberately excluded (step 5.4): live capture
/// stamps the SMS service-center time while the inbox import reads
/// the phone's received time, and the two can differ by minutes;
/// bank bodies carry amount, balance and an in-text stamp, so an
/// identical body from the same sender is the same transaction.
/// The body itself is never stored.
///
/// Audit L-24 exception: a transaction body with NO in-text stamp
/// and NO balance (some templates) would make two identical
/// movements on different days collide forever, so only for those
/// the Tehran received day joins the hash input. Stamped or
/// balance-carrying bodies keep the exact pre-existing
/// fingerprint, so stored fingerprints stay valid. Same-day
/// redelivery (live + import/catch-up) still dedupes; the known
/// residue is a redelivery whose two arrival stamps straddle
/// Tehran midnight, which would record twice -- accepted over
/// silently dropping every repeat movement.
Future<String> smsFingerprint(RawSms sms) {
  if (_isUnstampedBalanceless(sms)) {
    return _sha256Hex(
      '${sms.sender}|${sms.body}|${_tehranDay(sms.receivedAt)}',
    );
  }
  return _sha256Hex('${sms.sender}|${sms.body}');
}

/// Pre-L-24 fingerprint (sender + body only), for recognising an
/// unstamped/balanceless item stored before the day was added.
Future<String> _legacySmsFingerprint(RawSms sms) =>
    _sha256Hex('${sms.sender}|${sms.body}');

/// AES-256-GCM envelope for one background-inbox entry. The native
/// receiver implements the same format with a Keystore key; this
/// Dart implementation covers the catch-up path and is the tested
/// reference for the format. Output is `nonce.ciphertext.mac`,
/// base64 parts, and contains no plaintext.
class SmsInboxCrypto {
  SmsInboxCrypto(List<int> keyBytes)
    : _key = SecretKey(keyBytes),
      assert(keyBytes.length == 32, 'inbox key must be 32 bytes');

  final SecretKey _key;
  final _algorithm = AesGcm.with256bits();

  Future<String> encrypt(RawSms sms) async {
    final box = await _algorithm.encrypt(
      utf8.encode(jsonEncode(sms.toJson())),
      secretKey: _key,
    );
    String part(List<int> bytes) => base64Encode(bytes);
    return '${part(box.nonce)}.${part(box.cipherText)}.${part(box.mac.bytes)}';
  }

  Future<RawSms> decrypt(String envelope) async {
    final parts = envelope.split('.');
    if (parts.length != 3) {
      throw const FormatException('bad inbox envelope');
    }
    final clear = await _algorithm.decrypt(
      SecretBox(
        base64Decode(parts[1]),
        nonce: base64Decode(parts[0]),
        mac: Mac(base64Decode(parts[2])),
      ),
      secretKey: _key,
    );
    return RawSms.fromJson(
      (jsonDecode(utf8.decode(clear)) as Map).cast<String, Object?>(),
    );
  }
}

/// Silent-notification rules (R-028). The background notification
/// is always amount-free because parsing happens after unlock;
/// [content] is the foreground/parsed variant and still hides the
/// amount when hide-amounts is on.
class SmsNotificationPolicy {
  const SmsNotificationPolicy({
    required this.silentEnabled,
    required this.hideAmounts,
    this.quietStartHour = 23,
    this.quietEndHour = 7,
  });

  final bool silentEnabled;
  final bool hideAmounts;
  final int quietStartHour;
  final int quietEndHour;

  bool inQuietHours(DateTime now) {
    final hour = now.hour;
    if (quietStartHour <= quietEndHour) {
      return hour >= quietStartHour && hour < quietEndHour;
    }
    return hour >= quietStartHour || hour < quietEndHour;
  }

  bool shouldNotify(DateTime now) => silentEnabled && !inQuietHours(now);

  /// (title, body) for a parsed transaction. No amount, balance or
  /// account tail leaks when [hideAmounts] is on.
  (String, String) content(ParsedSms parsed) {
    if (hideAmounts || parsed.signedAmountRial == null) {
      return ('تراکنش تازه', 'برای بررسی و ثبت دلیل، لاکت را باز کنید');
    }
    final amount = formatToman(parsed.signedAmountRial!, showPlus: true);
    return ('تراکنش تازه', '$amount تومان');
  }

  /// Background variant: the message is not parsed yet, so the
  /// text stays generic regardless of settings.
  (String, String) get backgroundContent =>
      ('پیامک بانکی تازه', 'برای بررسی، لاکت را باز کنید');
}

/// Resolves an in-text Jalali stamp to a UTC instant (step 5.5,
/// R-042). Year-less stamps (Melli/Sepah/Refah) take the arrival
/// year, stepping back a year when that would land in the future
/// (a late-Esfand SMS arriving in Farvardin). Stamp times are
/// Asia/Tehran wall time (UTC+03:30, no DST since 2022). Returns
/// null for missing/invalid stamps; arrival time then rules.
DateTime? resolveSmsStamp(SmsDateTime? stamp, DateTime arrivalAt) {
  if (stamp == null) return null;
  var year = stamp.year;
  if (year != null && year < 100) year += 1400;
  year ??= jalaliFromGregorian(arrivalAt.toLocal()).year;
  DateTime build(int y) {
    final day = stamp.day.clamp(1, jalaliMonthDays(y, stamp.month));
    return gregorianFromJalali(JalaliDate(y, stamp.month, day)).add(
      Duration(hours: (stamp.hour ?? 0) - 3, minutes: (stamp.minute ?? 0) - 30),
    );
  }

  var resolved = build(year);
  if (stamp.year == null &&
      resolved.isAfter(arrivalAt.toUtc().add(const Duration(days: 1)))) {
    resolved = build(year - 1);
  }
  return resolved;
}

/// Outcome counts from one inbox drain.
class SmsDrainResult {
  const SmsDrainResult({
    required this.pendingReview,
    required this.ignored,
    required this.duplicates,
    this.recorded = 0,
    this.rejected = 0,
    this.unparsed = 0,
    this.newPendingSenders = 0,
    this.failed = 0,
    this.failedInboxIds = const [],
    this.droppedInboxIds = const [],
  });

  final int pendingReview;
  final int ignored;
  final int duplicates;

  /// Transactions recorded from approved senders (step 5.3).
  final int recorded;

  /// Items held in the rejected section (step 5.3).
  final int rejected;

  /// Unparsed items held in review (subset of [pendingReview];
  /// step 5.4 import counts).
  final int unparsed;

  /// Senders discovered for the first time by this drain (step
  /// 5.4 import counts).
  final int newPendingSenders;

  /// R-097 M22: messages whose processing threw. They do not
  /// block the rest of the drain; [failedInboxIds] redeliver on
  /// the next unlock, and after 3 failed attempts an entry is
  /// dropped ([droppedInboxIds], acked by the caller) so one
  /// poison message cannot retry forever. The catch-up inbox
  /// scan remains the recovery path for a dropped message.
  final int failed;
  final List<String> failedInboxIds;
  final List<String> droppedInboxIds;
}

/// Parses drained messages and routes them by sender approval
/// (step 5.3): approved sender + transaction records a transaction
/// at once; unknown sender queues pending approval and never
/// creates a transaction (R-010), unless it is confidently the
/// same bank as an already-approved sender on a bank-like
/// transaction SMS, in which case it auto-approves (R-094);
/// rejected sender is held in the rejected section silently
/// (R-021); unparsed items always wait in review, even from
/// approved senders. Non-transaction messages are kept as ignored
/// so misclassification stays visible (PRD 5.2); OTP merchant
/// hints stay on the ignored row for step 5.9.
/// Bank-like transaction shape required for same-bank sender
/// auto-approval (R-094): a parsed money movement with direction
/// and amount that also clears the bank-shaped score threshold.
bool _isBankLikeTransaction(ParsedSms parsed) =>
    parsed.kind == SmsKind.transaction &&
    parsed.isBankLike &&
    parsed.direction != null &&
    parsed.amountRial != null;

class SmsInboxProcessor {
  SmsInboxProcessor(this._db);

  final LocketDatabase _db;

  /// Global async lock (audit L-04): drain, catch-up and import
  /// can overlap (unlock drain + catch-up, owner-triggered import
  /// during a drain); serializing every process() run removes the
  /// check-then-insert race on fingerprints. Static because the
  /// callers construct separate processor instances for one DB.
  /// When idle the run starts immediately (no extra microtask
  /// hop, which would wedge fake-async widget tests); only a
  /// concurrent caller chains behind the active run. The chain
  /// itself never fails: one bad drain must not wedge later ones,
  /// while each caller still sees its own error.
  static Future<void>? _active;

  Future<SmsDrainResult> process(
    List<RawSms> messages, {
    bool reconcile = true,
  }) {
    final active = _active;
    final Future<SmsDrainResult> run;
    if (active == null) {
      run = _processLocked(messages, reconcile: reconcile);
    } else {
      run = active.then((_) => _processLocked(messages, reconcile: reconcile));
    }
    late final Future<void> chained;
    chained = run.then<void>(
      (_) {
        if (identical(_active, chained)) _active = null;
      },
      onError: (_) {
        if (identical(_active, chained)) _active = null;
      },
    );
    _active = chained;
    return run;
  }

  Future<SmsDrainResult> _processLocked(
    List<RawSms> messages, {
    required bool reconcile,
  }) async {
    final senders = SenderApprovalService(_db);
    var pending = 0;
    var ignored = 0;
    var duplicates = 0;
    var recorded = 0;
    var rejected = 0;
    var unparsed = 0;
    var newPendingSenders = 0;
    var autoApprovedAny = false;
    var failed = 0;
    final failedInboxIds = <String>[];
    final droppedInboxIds = <String>[];
    for (final sms in messages) {
      // Audit L-04: one message, one transaction -- sender
      // registration/auto-approval, inbox insert, transaction
      // recording and status land together or not at all, so a
      // crash or DB close mid-message redelivers cleanly instead
      // of leaving a fingerprint that dedupes the retry away.
      // R-097 M22: one poison message must not abort the whole
      // drain (and, unacked, every later drain).
      ({
        int pending,
        int ignored,
        int duplicates,
        int recorded,
        int rejected,
        int unparsed,
        int newPendingSenders,
        bool autoApproved,
      })?
      outcome;
      try {
        outcome = await _db.transaction(() => _processOne(sms, senders));
      } catch (_) {
        failed++;
        final inboxId = sms.inboxId;
        if (inboxId != null) {
          if (await _notePoisonFailure(inboxId)) {
            droppedInboxIds.add(inboxId);
          } else {
            failedInboxIds.add(inboxId);
          }
        }
        continue;
      }
      if (outcome == null) continue;
      pending += outcome.pending;
      ignored += outcome.ignored;
      duplicates += outcome.duplicates;
      recorded += outcome.recorded;
      rejected += outcome.rejected;
      unparsed += outcome.unparsed;
      newPendingSenders += outcome.newPendingSenders;
      autoApprovedAny = autoApprovedAny || outcome.autoApproved;
    }
    await senders.refreshBadge();
    if (autoApprovedAny) {
      // The native receiver's silent-notification list should
      // include the auto-approved sender right away (R-094),
      // not only after the next unlock. Best effort.
      await syncReceiverPrefs(_db);
    }
    // OTP merchant hints enrich their purchase whichever of the
    // two arrived first (step 5.9, R-030); stale hints expire.
    final otp = OtpMerchantService(_db);
    await otp.enrich();
    await otp.expireStaleHints();
    if (reconcile && recorded > 0) {
      // Live capture reconciles the variable window (R-042);
      // discrepancies queue for owner review, never auto-fixed.
      await ReconciliationService(_db).reconcileAll();
      // A fresh leg may complete an internal-transfer pair
      // (step 5.7, R-025), when the owner left detection on.
      await TransactionsService(_db)
          .detectInternalTransfers(enabled: transferDetectSetting.value);
      // A fresh transaction may match an open installment, debt,
      // check or bill (step 6.4, R-035): refresh the suggestion
      // badge; linking itself waits for the owner's tap.
      await TransactionLinkingService(_db).refreshBadge();
    }
    return SmsDrainResult(
      pendingReview: pending,
      ignored: ignored,
      duplicates: duplicates,
      recorded: recorded,
      rejected: rejected,
      unparsed: unparsed,
      newPendingSenders: newPendingSenders,
      failed: failed,
      failedInboxIds: failedInboxIds,
      droppedInboxIds: droppedInboxIds,
    );
  }

  /// Counts consecutive processing failures for one native
  /// inbox entry; true when it should be dropped (acked)
  /// instead of redelivered again. Counter lives in app_meta
  /// (never synced, no message content).
  Future<bool> _notePoisonFailure(String inboxId) async {
    try {
      final key = 'sms.poison.$inboxId';
      final row = await (_db.select(
        _db.appMeta,
      )..where((t) => t.key.equals(key))).getSingleOrNull();
      final attempts = (int.tryParse(row?.value ?? '') ?? 0) + 1;
      if (attempts >= 3) {
        await (_db.delete(_db.appMeta)..where((t) => t.key.equals(key))).go();
        return true;
      }
      await _db
          .into(_db.appMeta)
          .insertOnConflictUpdate(
            AppMetaCompanion.insert(
              key: key,
              value: '$attempts',
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    } catch (_) {
      // DB closing etc.: keep redelivering rather than drop.
    }
    return false;
  }

  /// Processes one message; the caller wraps this in a DB
  /// transaction (audit L-04). Returns this message's counts.
  Future<
    ({
      int pending,
      int ignored,
      int duplicates,
      int recorded,
      int rejected,
      int unparsed,
      int newPendingSenders,
      bool autoApproved,
    })
  >
  _processOne(RawSms sms, SenderApprovalService senders) async {
    var pending = 0;
    var ignored = 0;
    var duplicates = 0;
    var recorded = 0;
    var rejected = 0;
    var unparsed = 0;
    var newPendingSenders = 0;
    var autoApprovedAny = false;
    ({
      int pending,
      int ignored,
      int duplicates,
      int recorded,
      int rejected,
      int unparsed,
      int newPendingSenders,
      bool autoApproved,
    })
    counts() => (
      pending: pending,
      ignored: ignored,
      duplicates: duplicates,
      recorded: recorded,
      rejected: rejected,
      unparsed: unparsed,
      newPendingSenders: newPendingSenders,
      autoApproved: autoApprovedAny,
    );
    final fingerprint = await smsFingerprint(sms);
    var existing = await (_db.select(
      _db.smsInboxItems,
    )..where((t) => t.fingerprint.equals(fingerprint))).getSingleOrNull();
    if (existing == null && _isUnstampedBalanceless(sms)) {
      // Audit L-24 migration: the same message stored before the
      // day joined the fingerprint. Same Tehran day only, so a
      // genuine identical movement tomorrow still records.
      final legacy = await _legacySmsFingerprint(sms);
      final legacyItem = await (_db.select(
        _db.smsInboxItems,
      )..where((t) => t.fingerprint.equals(legacy))).getSingleOrNull();
      if (legacyItem != null &&
          _tehranDay(legacyItem.receivedAt) == _tehranDay(sms.receivedAt)) {
        existing = legacyItem;
      }
    }
    if (existing != null) {
      duplicates++;
      // R-084: re-scanning with a smarter parser identifies
      // previously unknown-bank messages; merge/relabel them
      // instead of leaving a duplicate unknown account.
      // R-094: a re-scan (import/catch-up) also re-reads the raw
      // evidence for a still-pending sender, so an existing
      // pending same-bank sender resolves here with full
      // confidence checks and its held items convert once.
      final senderRow = await (_db.select(
        _db.smsSenders,
      )..where((t) => t.senderId.equals(sms.sender))).getSingleOrNull();
      final senderPending =
          senderRow != null &&
          senderStatusOf(senderRow.status) == SenderStatus.pending;
      final senderApproved =
          senderRow != null &&
          senderStatusOf(senderRow.status) == SenderStatus.approved;
      if (senderApproved &&
          existing.status == 'pendingReview' &&
          existing.kind == SmsKind.transaction.name) {
        // Audit L-04 repair: an item left pendingReview by a
        // crash between inbox insert and recording (pre-
        // transaction data) converts now instead of being
        // swallowed as a duplicate forever. recordTransaction
        // is fingerprint-idempotent, so this cannot double-book.
        if (await senders.recordTransaction(existing)) recorded++;
      }
      if (existing.bank == BankId.unknown.name || senderPending) {
        final reparsed = parseBankSms(sms.body, sender: sms.sender);
        if (existing.bank == BankId.unknown.name &&
            reparsed.bank != BankId.unknown) {
          await senders.relabelIdentified(
            existing,
            bank: reparsed.bank,
            tail: reparsed.accountTail,
          );
        }
        if (senderPending) {
          final identification = identifyBankConfidently(
            sender: sms.sender,
            body: sms.body,
          );
          final auto = await senders.maybeAutoApprovePending(
            senderId: sms.sender,
            bank: reparsed.bank,
            confidentBank:
                identification.confident &&
                identification.bank == reparsed.bank,
            bankLikeTransaction: _isBankLikeTransaction(reparsed),
            accountTail: reparsed.accountTail,
          );
          recorded += auto.converted;
          if (auto.autoApproved) autoApprovedAny = true;
        }
      }
      return counts();
    }
    final parsed = parseBankSms(sms.body, sender: sms.sender);
    final registered = await (_db.select(
      _db.smsSenders,
    )..where((t) => t.senderId.equals(sms.sender))).getSingleOrNull();
    // Live capture sees every SMS, not just bank ones (phase-5
    // audit): a personal/advertising message from an
    // unregistered sender must not register a pending sender or
    // store anything, exactly like the 3-month import filter.
    // An OTP hint is the one exception: merchant + amount are
    // kept for enrichment (R-030) without registering the
    // gateway sender for approval.
    if (registered == null &&
        parsed.bank == BankId.unknown &&
        !parsed.isBankLike &&
        parsed.kind != SmsKind.transaction &&
        parsed.kind != SmsKind.otp) {
      ignored++;
      return counts();
    }
    final SenderStatus? senderStatus;
    if (registered == null && parsed.kind == SmsKind.otp) {
      senderStatus = null;
    } else {
      // R-094: auto-approval evidence comes from this message
      // itself: confident bank identification plus a bank-like
      // transaction shape. Anything weaker queues for the owner.
      final identification = identifyBankConfidently(
        sender: sms.sender,
        body: sms.body,
      );
      final seen = await senders.noteSeen(
        senderId: sms.sender,
        bankGuess: parsed.bank,
        seenAt: sms.receivedAt,
        confidentBank:
            identification.confident && identification.bank == parsed.bank,
        bankLikeTransaction: _isBankLikeTransaction(parsed),
        accountTail: parsed.accountTail,
      );
      senderStatus = seen.status;
      recorded += seen.autoConverted;
      if (seen.status == SenderStatus.approved &&
          (registered == null ||
              senderStatusOf(registered.status) == SenderStatus.pending)) {
        autoApprovedAny = true;
      }
      if (seen.isNew && seen.status == SenderStatus.pending) {
        newPendingSenders++;
      }
    }
    final now = DateTime.now().toUtc();
    final id = 'sms:$fingerprint';
    await _db
        .into(_db.smsInboxItems)
        .insert(
          SmsInboxItemsCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            sender: sms.sender,
            bank: parsed.bank.name,
            kind: parsed.kind.name,
            fingerprint: fingerprint,
            receivedAt: sms.receivedAt.toUtc(),
            status: 'pendingReview',
            direction: Value(parsed.direction?.name),
            amountRial: Value(parsed.amountRial),
            balanceRial: Value(parsed.balanceRial),
            feeRial: Value(parsed.feeRial),
            accountTail: Value(parsed.accountTail),
            typeHint: Value(parsed.typeHint.name),
            merchant: Value(parsed.merchant),
            description: Value(parsed.description),
            issues: Value(parsed.issues.join('; ')),
            inTextAt: Value(resolveSmsStamp(parsed.occurredAt, sms.receivedAt)),
            channel: Value(parsed.channel),
          ),
        );
    if (parsed.kind == SmsKind.nonTransaction || parsed.kind == SmsKind.otp) {
      await _setItemStatus(id, 'ignored');
      ignored++;
    } else if (senderStatus == SenderStatus.rejected) {
      await _setItemStatus(id, 'rejected');
      rejected++;
    } else if (senderStatus == SenderStatus.approved &&
        parsed.kind == SmsKind.transaction) {
      final item = await (_db.select(
        _db.smsInboxItems,
      )..where((t) => t.id.equals(id))).getSingle();
      if (await senders.recordTransaction(item)) {
        recorded++;
      } else {
        pending++;
      }
    } else {
      pending++;
      if (parsed.kind == SmsKind.unparsed) unparsed++;
    }
    return counts();
  }

  Future<void> _setItemStatus(String id, String status) =>
      (_db.update(_db.smsInboxItems)..where((t) => t.id.equals(id))).write(
        SmsInboxItemsCompanion(
          status: Value(status),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
}

/// Platform bridge to the Android receiver/permissions. Every call
/// fails soft (unsupported platform, e.g. Windows) so the app never
/// blocks on SMS plumbing.
class SmsPlatform {
  SmsPlatform([MethodChannel? channel, bool? supported])
    : _channel = channel ?? const MethodChannel('ir.locket.locket/sms'),
      _supported = supported ?? defaultTargetPlatform == TargetPlatform.android;

  final MethodChannel _channel;
  final bool _supported;

  /// SMS reading exists only on the Android phone (step 9.3).
  /// Windows receives the parsed transactions through sync; the
  /// raw message never leaves the phone (R-047). UI uses this to
  /// label the feature phone-only instead of offering a dead
  /// permission button.
  bool get isSupported => _supported;

  Future<bool> hasPermission() async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>('hasPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Requests RECEIVE_SMS + READ_SMS (+ POST_NOTIFICATIONS). Only
  /// ever called from the explanation page after the user taps
  /// enable; never on cold start.
  Future<bool> requestPermission() async {
    if (!_supported) return false;
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// Mirrors the flags the native receiver needs while the
  /// database is locked (tracking on/off, silent notifications,
  /// quiet hours). No amounts or message data cross here.
  Future<void> setReceiverPrefs({
    required bool trackingEnabled,
    required bool silentNotifications,
    List<String> notifySenderIds = const [],
  }) async {
    try {
      await _channel.invokeMethod<void>('setReceiverPrefs', {
        'trackingEnabled': trackingEnabled,
        'silentNotifications': silentNotifications,
        'notifySenderIds': notifySenderIds,
      });
    } catch (_) {
      // Best effort (Windows / tests / no receiver): the next
      // unlock retries, and SMS processing must never fail here.
    }
  }

  /// Decrypts the native background inbox WITHOUT deleting it
  /// (audit M9). Call [ackInbox] with the ids after processing
  /// succeeds; unacked entries redeliver next unlock and
  /// fingerprint dedupe keeps recording exactly-once.
  Future<List<RawSms>> drainInbox() async {
    try {
      final raw = await _channel.invokeListMethod<Object?>('drainInbox');
      if (raw == null) return const [];
      return [
        for (final entry in raw)
          if (entry is Map) RawSms.fromJson(entry.cast<String, Object?>()),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      // Audit L-30: a failed drain is not "0 messages".
      throw StateError('sms inbox unavailable: ${e.code}');
    }
  }

  /// Deletes native inbox entries Dart has processed (audit M9).
  Future<void> ackInbox(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      await _channel.invokeMethod<void>('ackInbox', {'ids': ids});
    } catch (_) {
      // Best effort: unacked entries redeliver and dedupe.
    }
  }

  /// Count of inbox messages at/after [since] for honest
  /// scanned/total progress (R-083). Null when unsupported.
  Future<int?> countInbox({required DateTime since}) async {
    if (!_supported) return null;
    try {
      return await _channel.invokeMethod<int>('countInbox', {
        'sinceMs': since.millisecondsSinceEpoch,
      });
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// One page of the Android SMS inbox for the 3-month import
  /// (step 5.4, R-026), oldest first. Raw bodies cross into Dart
  /// memory only and are discarded after parsing (R-047). Empty
  /// when unsupported (Windows) or permission is missing.
  Future<List<RawSms>> fetchInboxPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async {
    try {
      final raw = await _channel.invokeListMethod<Object?>('fetchInbox', {
        'sinceMs': since.millisecondsSinceEpoch,
        'offset': offset,
        'limit': limit,
      });
      if (raw == null) return const [];
      return [
        for (final entry in raw)
          if (entry is Map) RawSms.fromJson(entry.cast<String, Object?>()),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException catch (e) {
      throw StateError('sms inbox unavailable: ${e.code}');
    }
  }
}

/// Sender IDs the native receiver may post the silent
/// notification for (phase-5 audit): approved senders only, so a
/// personal SMS never announces itself as a bank message, and a
/// sender whose linked cards all muted transaction notifications
/// stays quiet (per-card setting, step 5.6). A sender with no
/// linked card yet defaults to notify.
Future<List<String>> notifySenderIds(LocketDatabase db) async {
  final approved = await (db.select(
    db.smsSenders,
  )..where((t) => t.status.equals(SenderStatus.approved.name))).get();
  if (approved.isEmpty) return const [];
  final accounts = await (db.select(
    db.bankAccounts,
  )..where((t) => t.deletedAt.isNull())).get();
  final result = <String>[];
  for (final sender in approved) {
    final linked = accounts.where((a) => a.senderId == sender.senderId);
    if (linked.isEmpty || linked.any((a) => a.notifyTransactions)) {
      result.add(sender.senderId);
    }
  }
  result.sort();
  return result;
}

/// Mirrors tracking/silent/notify-sender state to the native
/// receiver. Call after unlock and after approval or per-card
/// notification changes; best effort, never blocks the UI.
Future<void> syncReceiverPrefs(
  LocketDatabase? db, {
  SmsPlatform? platform,
}) async {
  await (platform ?? SmsPlatform()).setReceiverPrefs(
    trackingEnabled: smsTrackingSetting.value,
    silentNotifications: silentNotificationsSetting.value,
    notifySenderIds: db == null ? const [] : await notifySenderIds(db),
  );
}
