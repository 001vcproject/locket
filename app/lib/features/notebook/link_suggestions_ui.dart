/// Link-suggestion card and manual pickers (step 6.4, R-035),
/// Sadaf Stage 6 (R-092, N15-N17).
///
/// Shared by the notifications center, Home attention (via the
/// center), the obligation detail and the transaction detail:
/// every surface shows the same pair and the same two owner
/// choices, confirm or reject. Nothing links from here without
/// the confirm tap; pickers and the confirm step are sheets,
/// never dialogs.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/tokens.dart';
import '../accounting/accounts.dart' show transactionTitle;
import '../accounting/transactions.dart' show jalaliDayLabel;
import 'obligations.dart';
import 'transaction_linking.dart';

/// Persian explanation of what confirming would record.
String linkEffectText(LinkSuggestion suggestion) {
  final hidden = hideAmountsSetting.value;
  String toman(int rial) =>
      hidden ? '•••••• تومان' : '${formatToman(rial)} تومان';
  final obligation = suggestion.obligation;
  if (obligation == null) {
    return 'با تأیید، این یادآوری انجام‌شده می‌شود.';
  }
  final payment = suggestion.paymentRial;
  if (payment >= obligation.remainingRial) {
    return 'با تأیید، «${obligation.obligation.title}» تسویه می‌شود.';
  }
  final rest = obligation.remainingRial - payment;
  return 'با تأیید، ${toman(payment)} پرداخت ثبت می‌شود و '
      '${toman(rest)} مانده باز می‌ماند.';
}

/// N15: one suggested pair with confirm/reject. [onConfirm]
/// and [onReject] do the write and reload their surface;
/// nothing is linked until تأیید پیوند is tapped.
class LinkSuggestionCard extends StatelessWidget {
  const LinkSuggestionCard({
    super.key,
    required this.suggestion,
    required this.onConfirm,
    required this.onReject,
  });

  final LinkSuggestion suggestion;
  final VoidCallback onConfirm;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final hidden = hideAmountsSetting.value;
    final s = suggestion;
    return Container(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SadafTag(label: 'پیشنهاد پیوند', tone: SadafTone.pos),
              const SizedBox(width: SadafSpace.s2),
              Expanded(
                child: Text(
                  'این تراکنش، ${s.targetKindLabel} «${s.targetTitle}» است؟',
                  style: sadafText(SadafType.body, FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s2),
          Text(
            '${transactionTitle(s.tx)}، ${s.bankName}، '
            '${jalaliDayLabel(s.txAt)} · '
            '${hidden ? '•••••• تومان' : '${formatToman(s.tx.amountRial)} تومان'}',
            style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s1),
          Text(
            s.isExact
                ? 'مبلغ دقیقاً به اندازه ${s.targetKindLabel} است. '
                      '${linkEffectText(s)}'
                : 'مبلغ نزدیک است'
                      '${hidden ? '' : ' (اختلاف ${formatToman(s.diffRial)} تومان)'}. '
                      '${linkEffectText(s)}',
            style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s3),
          Row(
            children: [
              Expanded(
                child: SadafButton(label: 'تأیید پیوند', onTap: onConfirm),
              ),
              const SizedBox(width: SadafSpace.s3),
              Expanded(
                child: SadafButton(
                  label: 'رد کردن',
                  kind: SadafButtonKind.secondary,
                  onTap: onReject,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// N16 (obligation side): recent unlinked transactions in the
/// settling direction. Returns the chosen transaction id, or
/// null. The caller confirms the effect before linking
/// (different amounts allowed, PRD 5).
Future<String?> showObligationTxPicker(
  BuildContext context, {
  required LocketDatabase database,
  required ObligationEntry entry,
}) async {
  final candidates = await TransactionLinkingService(database)
      .transactionsForObligation(entry);
  if (!context.mounted) return null;
  final hidden = hideAmountsSetting.value;
  return showSadafSheet<String>(
    context,
    semanticLabel: 'پیوند با تراکنش بانکی',
    child: _PickerSheet(
      title: 'پیوند با تراکنش بانکی',
      emptyMessage:
          'تراکنش بانکی پیوندنخورده‌ای در جهت درست پیدا نشد. '
          'تراکنش‌ها از پیامک بانک‌های تأییدشده می‌آیند.',
      children: [
        for (final candidate in candidates)
          SadafRow(
            title: transactionTitle(candidate.tx),
            caption:
                '${candidate.bankName}، ${jalaliDayLabel(candidate.txAt)}'
                '${candidate.isExact ? '، مبلغ دقیق' : ''}',
            icon: candidate.isCredit
                ? Icons.arrow_downward
                : Icons.arrow_upward,
            tone: candidate.isCredit ? SadafTone.pos : SadafTone.normal,
            trailing: SadafAmount(
              rial: candidate.isCredit
                  ? candidate.tx.amountRial
                  : -candidate.tx.amountRial,
              hidden: hidden,
              showPlus: candidate.isCredit,
              color: candidate.isCredit ? SadafColor.pos : SadafColor.ink,
            ),
            onTap: () => Navigator.of(context).pop(candidate.tx.id),
          ),
      ],
    ),
  );
}

/// N16 (transaction side): open obligations in the settling
/// direction plus amount-bearing reminders. Returns the
/// chosen target, or null.
Future<(LinkTargetKind, String)?> showTxTargetPicker(
  BuildContext context, {
  required LocketDatabase database,
  required BankTransaction tx,
}) async {
  final targets = await TransactionLinkingService(database)
      .targetsForTransaction(tx);
  if (!context.mounted) return null;
  final hidden = hideAmountsSetting.value;
  return showSadafSheet<(LinkTargetKind, String)>(
    context,
    semanticLabel: 'پیوند دستی به دفترچه',
    child: _PickerSheet(
      title: 'پیوند دستی به دفترچه',
      emptyMessage:
          'مورد بازی در دفترچه برای این جهت تراکنش نیست. '
          'اول بدهی، قسط، چک یا یادآوری قبض بسازید.',
      children: [
        for (final entry in targets.obligations)
          SadafRow(
            title: entry.obligation.title,
            caption: hidden
                ? entry.subtitleWithoutAmount
                : 'مانده ${formatToman(entry.remainingRial)} تومان',
            icon: Icons.receipt_long_outlined,
            showChevron: true,
            onTap: () =>
                Navigator.of(context)
                    .pop((LinkTargetKind.obligation, entry.obligation.id)),
          ),
        for (final entry in targets.reminders)
          SadafRow(
            title: entry.reminder.title,
            caption: hidden ? entry.subtitleWithoutAmount : entry.subtitle,
            icon: Icons.alarm_outlined,
            showChevron: true,
            onTap: () =>
                Navigator.of(context)
                    .pop((LinkTargetKind.reminder, entry.reminder.id)),
          ),
      ],
    ),
  );
}

class _PickerSheet extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    required this.emptyMessage,
    required this.children,
  });

  final String title;
  final String emptyMessage;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SadafSpace.s5,
        0,
        SadafSpace.s5,
        SadafSpace.s6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: sadafText(SadafType.title, FontWeight.w800)),
          const SizedBox(height: SadafSpace.s3),
          if (children.isEmpty)
            SadafEmptyState(
              icon: Icons.link_off_outlined,
              message: emptyMessage,
            )
          else
            SadafList(children: children),
        ],
      ),
    );
  }
}

/// N17 confirm sheet for a manual link, spelling out the
/// effect on the remaining amount before anything is written.
Future<bool> confirmManualLink(
  BuildContext context, {
  required String targetTitle,
  required int paymentRial,
  required int remainingRial,
}) async {
  final hidden = hideAmountsSetting.value;
  String toman(int rial) =>
      hidden ? '•••••• تومان' : '${formatToman(rial)} تومان';
  final rest = remainingRial - paymentRial;
  final effect = rest <= 0
      ? '«$targetTitle» تسویه می‌شود.'
      : '${toman(paymentRial)} پرداخت ثبت می‌شود و '
            '${toman(rest)} مانده باز می‌ماند.';
  final ok = await showSadafSheet<bool>(
    context,
    semanticLabel: 'پیوند این تراکنش؟',
    child: Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s5,
          0,
          SadafSpace.s5,
          SadafSpace.s6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'پیوند این تراکنش؟',
              style: sadafText(SadafType.title, FontWeight.w800),
            ),
            const SizedBox(height: SadafSpace.s2),
            Text(
              '$effect پیوند فقط با تأیید شما ثبت می‌شود و هر وقت '
              'خواستید می‌توانید برش دارید.',
              style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
            ),
            const SizedBox(height: SadafSpace.s4),
            SadafButton(
              label: 'تأیید پیوند',
              onTap: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: SadafSpace.s2),
            SadafButton(
              label: 'انصراف',
              kind: SadafButtonKind.text,
              onTap: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    ),
  );
  return ok == true;
}
