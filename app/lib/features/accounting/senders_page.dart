/// SMS senders (C09), Sadaf Phase 2 Stage 5 (R-092).
///
/// Pending rows (swipe or labelled buttons), approved, rejected,
/// and the import entry at the bottom, per SCREENS.md C09.
/// Detected-bank details (R-082: last balance + date, latest
/// transaction, count, masked tail) stay; hide-amounts masks
/// money and tail. Approval logic is untouched.
library;

import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/motion.dart';
import '../../design/components.dart';
import '../../design/states.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import 'accounts_page.dart' show jalaliDateTimeLabel;
import 'sender_approval.dart';
import 'sms_import_page.dart';
import 'sms_inbox.dart';

class SmsSendersPage extends StatefulWidget {
  const SmsSendersPage({super.key, this.database});

  /// Encrypted database opened at unlock; null in sample tests.
  final LocketDatabase? database;

  @override
  State<SmsSendersPage> createState() => _SmsSendersPageState();
}

class _SmsSendersPageState extends State<SmsSendersPage> {
  Map<SenderStatus, List<SenderReview>>? _review;
  bool _busy = false;

  SenderApprovalService? get _service =>
      widget.database == null ? null : SenderApprovalService(widget.database!);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = _service;
    if (service == null) return;
    final review = await service.review();
    if (mounted) setState(() => _review = review);
  }

  Future<void> _act(
    Future<String> Function(SenderApprovalService) action,
  ) async {
    final service = _service;
    if (service == null || _busy) return;
    setState(() => _busy = true);
    try {
      final message = await action(service);
      unawaited(syncReceiverPrefs(widget.database));
      await _load();
      if (mounted) showSadafToast(context, message: message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve(SenderReview item) => _act((s) async {
    final recorded = await s.approve(item.sender.senderId);
    return recorded == 0
        ? 'فرستنده تأیید شد؛ ردیابی از حالا فعال است.'
        : 'فرستنده تأیید شد و ${faNum(recorded)} تراکنش ثبت شد.';
  });

  Future<void> _reject(SenderReview item) => _act((s) async {
    await s.reject(item.sender.senderId);
    return 'فرستنده رد شد و در بخش ردشده می‌ماند.';
  });

  @override
  Widget build(BuildContext context) {
    final review = _review;
    return SadafPage(
      title: 'فرستنده‌های پیامک',
      caption: 'تأیید و رد فرستنده‌های بانکی',
      children: [
        Text(
          'تا وقتی فرستنده‌ای را تأیید نکنید، پیامک‌هایش '
          'به‌عنوان تراکنش ثبت نمی‌شوند؛ مگر فرستندهٔ تازه‌ای که '
          'به‌روشنی از همان بانکِ تأییدشده باشد، که خودکار تأیید '
          'می‌شود و هر وقت بخواهید می‌توانید تأییدش را لغو کنید.',
          style: sadafText(SadafType.body, FontWeight.w500, SadafColor.ink2),
        ),
        if (widget.database == null)
          const Padding(
            padding: EdgeInsets.only(top: SadafSpace.s6),
            child: SadafEmptyState(
              icon: Icons.lock_outline,
              message: 'برای دیدن فرستنده‌ها، اول قفل برنامه را باز کنید.',
            ),
          )
        else if (review == null)
          const Padding(
            padding: EdgeInsets.only(top: SadafSpace.s4),
            child: SadafSkeleton(bars: 3),
          )
        else ...[
          const SadafSectionTitle('در انتظار تأیید'),
          if (review[SenderStatus.pending]!.isEmpty)
            _emptyLine('فرستنده‌ای در انتظار تأیید نیست.')
          else
            for (final item in review[SenderStatus.pending]!) ...[
              _pendingCard(item),
              const SizedBox(height: SadafSpace.s3),
            ],
          const SadafSectionTitle('تأییدشده'),
          if (review[SenderStatus.approved]!.isEmpty)
            _emptyLine('هنوز فرستنده‌ای تأیید نشده است.')
          else
            SadafList(
              children: [
                for (final item in review[SenderStatus.approved]!)
                  _approvedRow(item),
              ],
            ),
          const SadafSectionTitle('ردشده'),
          if (review[SenderStatus.rejected]!.isEmpty)
            _emptyLine('فرستنده‌ای رد نشده است.')
          else
            SadafList(
              children: [
                for (final item in review[SenderStatus.rejected]!)
                  _rejectedRow(item),
              ],
            ),
          const SizedBox(height: SadafSpace.s5),
          SadafButton(
            label: 'وارد کردن سه ماه اخیر',
            kind: SadafButtonKind.secondary,
            icon: Icons.download_outlined,
            onTap: () => Navigator.of(context).push(
              SadafPageRoute<void>(
                builder: (_) => SmsImportPage(database: widget.database),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _emptyLine(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: SadafSpace.s2),
    child: Text(
      text,
      style: sadafText(SadafType.body, FontWeight.w500, SadafColor.ink2),
    ),
  );

  String _bankTitle(SenderReview item) => bankDisplayName(item.sender.bank);

  Widget _pendingCard(SenderReview item) {
    final card = Container(
      padding: const EdgeInsets.all(SadafSpace.s4),
      decoration: BoxDecoration(
        color: SadafColor.surface,
        borderRadius: BorderRadius.circular(SadafRadius.lg),
        border: Border.all(color: SadafColor.edge),
        boxShadow: const [SadafShadow.surface],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _bankTitle(item),
                  style: sadafText(SadafType.body, FontWeight.w800),
                ),
              ),
              const Icon(
                Icons.mark_email_unread_outlined,
                color: SadafColor.accentText,
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s1),
          Text(
            senderReviewDetails(item),
            style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s3),
          Row(
            children: [
              Expanded(
                child: SadafButton(
                  label: 'تأیید',
                  onTap: _busy ? null : () => _approve(item),
                ),
              ),
              const SizedBox(width: SadafSpace.s3),
              Expanded(
                child: SadafButton(
                  label: 'رد',
                  kind: SadafButtonKind.secondary,
                  onTap: _busy ? null : () => _reject(item),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    // Swipe shortcut (labelled buttons stay primary): drag right
    // approves, drag left rejects, commit at 96px.
    return SadafSwipeRow(
      doneLabel: 'تأیید',
      snoozeLabel: 'رد',
      onDone: _busy ? null : () => _approve(item),
      onSnooze: _busy ? null : () => _reject(item),
      child: card,
    );
  }

  Widget _approvedRow(SenderReview item) => SadafRow(
    title: _bankTitle(item),
    // The sender id lives in the details line only (R-094
    // part 3: it used to repeat in the status line too).
    caption: 'ردیابی فعال است\n${senderReviewDetails(item)}',
    // Status + every R-082 detail line (sender/account/count,
    // last balance + date, last transaction, last SMS); the
    // default two-line cap truncated the balance away.
    captionMaxLines: 6,
    icon: Icons.check_circle_outline,
    tone: SadafTone.pos,
    trailing: Semantics(
      button: true,
      label: 'لغو تأیید ${item.sender.senderId}',
      child: GestureDetector(
        onTap: _busy
            ? null
            : () => _act((s) async {
                await s.revoke(item.sender.senderId);
                return 'تأیید فرستنده لغو شد؛ ردیابی متوقف شد.';
              }),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SadafSpace.s2,
            vertical: SadafSpace.s2,
          ),
          child: Text(
            'لغو تأیید',
            style: sadafText(SadafType.sm, FontWeight.w700, SadafColor.neg),
          ),
        ),
      ),
    ),
  );

  Widget _rejectedRow(SenderReview item) => Padding(
    padding: const EdgeInsets.all(SadafSpace.s4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                _bankTitle(item),
                style: sadafText(SadafType.body, FontWeight.w800),
              ),
            ),
            const Icon(Icons.block_outlined, color: SadafColor.neg),
          ],
        ),
        const SizedBox(height: SadafSpace.s1),
        Text(
          'پیامک‌هایش ثبت نمی‌شوند\n'
          '${senderReviewDetails(item)}',
          style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
        ),
        const SizedBox(height: SadafSpace.s3),
        Row(
          children: [
            Expanded(
              child: SadafButton(
                label: 'بازگردانی',
                kind: SadafButtonKind.secondary,
                onTap: _busy
                    ? null
                    : () => _act((s) async {
                        await s.restore(item.sender.senderId);
                        return 'فرستنده به بخش در انتظار تأیید برگشت.';
                      }),
              ),
            ),
            const SizedBox(width: SadafSpace.s3),
            Expanded(
              child: SadafButton(
                label: 'تأیید',
                onTap: _busy ? null : () => _approve(item),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Rich detected-bank details (R-082): last balance + its date,
/// latest transaction, count and masked tail, so the owner can
/// tell which bank a sender is. Hide-amounts masks money + tail.
String senderReviewDetails(SenderReview item) {
  final hidden = hideAmountsSetting.value;
  final lines = <String>[
    '${item.sender.senderId}'
        '${item.previewTail == null || hidden ? '' : ' · حساب ••••${toPersianDigits(item.previewTail!)}'}'
        ' · ${faNum(item.transactionCount)} تراکنش',
  ];
  if (item.lastBalanceRial != null) {
    final when = item.lastBalanceAt == null
        ? ''
        : ' (${jalaliDateTimeLabel(item.lastBalanceAt!)})';
    lines.add(
      hidden
          ? 'آخرین موجودی: •••• تومان$when'
          : 'آخرین موجودی: ${formatToman(item.lastBalanceRial!)} تومان$when',
    );
  }
  if (item.previewAmountRial != null && !hidden) {
    final dir = item.previewAmountRial! >= 0 ? 'واریز' : 'برداشت';
    lines.add(
      'آخرین تراکنش: $dir ${formatToman(item.previewAmountRial!.abs())} تومان',
    );
  }
  if (item.latestAt != null) {
    lines.add('آخرین پیامک: ${jalaliDateTimeLabel(item.latestAt!)}');
  }
  return lines.join('\n');
}
