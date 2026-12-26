/// Discrepancy review (C12-C13), Sadaf Phase 2 Stage 5
/// (R-092). Facts card, confirm-adjustment sheet, reviewed /
/// reject, undo per SCREENS.md. Nothing is fixed silently: the
/// owner confirms the system-computed adjustment. Reconciliation
/// logic is untouched; a successful adjustment plays the chain
/// success moment (MOTION.md #10).
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../design/accounting_ui.dart';
import '../../design/components.dart';
import '../../design/states.dart';
import '../../design/surfaces.dart';
import '../../design/toast.dart';
import '../../design/tokens.dart';
import 'reconciliation.dart';
import 'sender_approval.dart' show bankDisplayName;

class DiscrepancyPage extends StatefulWidget {
  const DiscrepancyPage({super.key, this.database});

  /// Encrypted database opened at unlock; null in sample tests.
  final LocketDatabase? database;

  @override
  State<DiscrepancyPage> createState() => _DiscrepancyPageState();
}

class _DiscrepancyPageState extends State<DiscrepancyPage> {
  List<DiscrepancyReview>? _reviews;
  bool _busy = false;

  ReconciliationService? get _service =>
      widget.database == null ? null : ReconciliationService(widget.database!);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = _service;
    if (service == null) return;
    final reviews = await service.review();
    if (mounted) setState(() => _reviews = reviews);
  }

  Future<void> _act(
    Future<String> Function(ReconciliationService) action, {
    bool chainSuccess = false,
  }) async {
    final service = _service;
    if (service == null || _busy) return;
    setState(() => _busy = true);
    try {
      final message = await action(service);
      await _load();
      if (mounted) {
        if (chainSuccess) {
          showSadafSuccess(
            context,
            label: message,
            kind: SadafSuccessKind.chain,
          );
        } else {
          showSadafToast(context, message: message);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmAdjustment(DiscrepancyReview review) async {
    final confirmed = await showSadafSheet<bool>(
      context,
      semanticLabel: 'تأیید اصلاح موجودی',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          SadafSpace.s4,
          0,
          SadafSpace.s4,
          SadafSpace.s5,
        ),
        child: Builder(
          builder: (sheetContext) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تأیید اصلاح موجودی',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s3),
              Text(
                'یک تراکنش اصلاحی به اندازه اختلاف ثبت می‌شود تا '
                'زنجیره موجودی کامل شود. مبلغ را لاکت حساب کرده و '
                'شما چیزی وارد نمی‌کنید. هر وقت بخواهید '
                'می‌توانید واگردانی کنید.',
                style: sadafText(
                  SadafType.body,
                  FontWeight.w500,
                  SadafColor.ink2,
                ),
              ),
              const SizedBox(height: SadafSpace.s5),
              SadafButton(
                label: 'تأیید اصلاح',
                onTap: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: SadafSpace.s2),
              SadafButton(
                label: 'انصراف',
                kind: SadafButtonKind.text,
                onTap: () => Navigator.of(sheetContext).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _act((service) async {
      final done = await service.acceptAdjustment(review.discrepancy.id);
      return done
          ? 'موجودی اصلاح شد'
          : 'اصلاح انجام نشد؛ مغایرت را دوباره بررسی کنید';
    }, chainSuccess: true);
  }

  String _statusLabel(String status) => switch (status) {
    'reviewed' => 'بررسی شد',
    'rejected' => 'اصلاح رد شد',
    'adjusted' => 'اصلاح شد',
    'resolved' => 'با پیامک تازه کامل شد',
    _ => 'در انتظار بررسی',
  };

  @override
  Widget build(BuildContext context) {
    final reviews = _reviews;
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => SadafPage(
        title: 'بازبینی مغایرت‌ها',
        caption: 'اصلاح موجودی فقط با تأیید شما',
        children: [
          if (widget.database == null)
            const Padding(
              padding: EdgeInsets.only(top: SadafSpace.s6),
              child: SadafEmptyState(
                icon: Icons.lock_outline,
                message: 'برای دیدن مغایرت‌ها، اول قفل برنامه را باز کنید.',
              ),
            )
          else if (reviews == null)
            const SadafSkeleton(bars: 3, barHeight: 92)
          else if (reviews.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: SadafSpace.s6),
              child: SadafEmptyState(
                icon: Icons.verified_outlined,
                message: 'مغایرتی برای بازبینی نیست. زنجیره موجودی کامل است.',
              ),
            )
          else
            for (final review in reviews) ...[
              _card(review, hidden),
              const SizedBox(height: SadafSpace.s4),
            ],
        ],
      ),
    );
  }

  Widget _card(DiscrepancyReview review, bool hidden) {
    final disc = review.discrepancy;
    final status = discrepancyStatusOf(disc.status);
    final bank = bankDisplayName(review.account.bank);
    final tail = review.account.accountTail;
    String money(int rial) =>
        hidden ? '•••••• تومان' : '${formatToman(rial)} تومان';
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
            children: [
              Expanded(
                child: Text(
                  'مغایرت موجودی $bank'
                  '${tail == null ? '' : ' ••••${toPersianDigits(tail)}'}',
                  style: sadafText(SadafType.body, FontWeight.w800),
                ),
              ),
              const Icon(Icons.warning_amber_outlined, color: SadafColor.warn),
            ],
          ),
          const SizedBox(height: SadafSpace.s1),
          Text(
            disc.kind == DiscrepancyKind.duplicate.name
                ? 'این تراکنش شبیه تراکنش قبلی است و شاید تکراری باشد.'
                : 'احتمالاً یک پیامک بانکی نرسیده یا خوانده نشده است.',
            style: sadafText(SadafType.sm, FontWeight.w500, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s2),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SadafTag(
              label: _statusLabel(disc.status),
              tone: status == DiscrepancyStatus.open
                  ? SadafTone.warn
                  : SadafTone.pos,
            ),
          ),
          const SizedBox(height: SadafSpace.s3),
          SadafFactList(
            facts: [
              ('موجودی مورد انتظار', money(disc.expectedRial)),
              ('موجودی اعلام‌شده بانک', money(disc.actualRial)),
              (
                'اختلاف',
                hidden
                    ? '•••••• تومان'
                    : '${formatToman(disc.diffRial, showPlus: true)} تومان',
              ),
            ],
          ),
          const SizedBox(height: SadafSpace.s4),
          if (status == DiscrepancyStatus.open) ...[
            SadafButton(
              label: 'تأیید اصلاح موجودی',
              onTap: _busy ? null : () => _confirmAdjustment(review),
            ),
            const SizedBox(height: SadafSpace.s3),
            Row(
              children: [
                Expanded(
                  child: SadafButton(
                    label: 'بررسی شد',
                    kind: SadafButtonKind.secondary,
                    onTap: _busy
                        ? null
                        : () => _act((service) async {
                            await service.markReviewed(disc.id);
                            return 'به‌عنوان بررسی‌شده ثبت شد';
                          }),
                  ),
                ),
                const SizedBox(width: SadafSpace.s3),
                Expanded(
                  child: SadafButton(
                    label: 'رد اصلاح',
                    kind: SadafButtonKind.secondary,
                    onTap: _busy
                        ? null
                        : () => _act((service) async {
                            await service.rejectAdjustment(disc.id);
                            return 'اصلاح رد شد';
                          }),
                  ),
                ),
              ],
            ),
          ] else if (status != DiscrepancyStatus.resolved)
            SadafButton(
              label: 'واگردانی',
              kind: SadafButtonKind.secondary,
              onTap: _busy
                  ? null
                  : () => _act((service) async {
                      final done = await service.undo(disc.id);
                      return done ? 'واگردانی شد' : 'واگردانی انجام نشد';
                    }),
            ),
        ],
      ),
    );
  }
}
