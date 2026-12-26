// Shared Sadaf accounting surfaces, Phase 2 Stage 5 (R-092):
// page scaffold, section titles, fact lists and the transaction
// row used by Accounts, Transactions, Home recent and search.
// Data is always passed in from real logic; no sample data here.
import 'package:material_ui/material_ui.dart';

import '../core/money.dart' show formatToman, toPersianDigits;
import 'components.dart';
import 'motion.dart';
import 'tokens.dart';

TextStyle sadafText(double s, FontWeight w, [Color c = SadafColor.ink]) =>
    SadafType.style(s, w, color: c);

/// Sub-page scaffold: ambient is painted by the app builder; this
/// adds the Sadaf header (back glass circle, title, caption, up
/// to two actions) and a centred, capped scrolling column.
class SadafPage extends StatelessWidget {
  const SadafPage({
    super.key,
    required this.title,
    this.caption,
    this.actions = const [],
    required this.children,
    this.bottomPadding = 40,
  });
  final String title;
  final String? caption;
  final List<Widget> actions;
  final List<Widget> children;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 600;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                wide ? bottomPadding : bottomPadding + 24,
              ),
              children: [
                SadafHeader(
                  title: title,
                  caption: caption,
                  actions: actions,
                  onBack: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(height: SadafSpace.s4),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class SadafSectionTitle extends StatelessWidget {
  const SadafSectionTitle(
    this.title, {
    super.key,
    this.actionLabel,
    this.onAction,
  });
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: SadafSpace.s5, bottom: SadafSpace.s3),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: sadafText(SadafType.title, FontWeight.w800),
            ),
          ),
        ),
        if (actionLabel != null)
          Semantics(
            button: true,
            label: actionLabel,
            child: GestureDetector(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: SadafSpace.s2,
                  vertical: SadafSpace.s1,
                ),
                child: Text(
                  actionLabel!,
                  style: sadafText(
                    SadafType.sm,
                    FontWeight.w700,
                    SadafColor.accentText,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Label/value fact list in a white card (detail sheet, import
/// counts, discrepancy amounts).
class SadafFactList extends StatelessWidget {
  const SadafFactList({super.key, required this.facts});
  final List<(String, String)> facts;
  @override
  Widget build(BuildContext context) => SadafList(
    children: [
      for (final (label, value) in facts)
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SadafSpace.s4,
            vertical: SadafSpace.s3,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: sadafText(
                    SadafType.body,
                    FontWeight.w500,
                    SadafColor.ink2,
                  ),
                ),
              ),
              const SizedBox(width: SadafSpace.s3),
              Flexible(
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  style: sadafText(SadafType.body, FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// Signed integer-Toman figure; hidden is dots, never blur.
class SadafAmount extends StatelessWidget {
  const SadafAmount({
    super.key,
    required this.rial,
    this.hidden = false,
    this.showPlus = false,
    this.size = SadafType.body,
    this.color,
    this.unit = false,
  });
  final int rial;
  final bool hidden;
  final bool showPlus;
  final double size;
  final Color? color;
  final bool unit;
  @override
  Widget build(BuildContext context) {
    final figure = hidden ? '••••••' : formatToman(rial, showPlus: showPlus);
    return Semantics(
      label: hidden ? 'مبلغ پنهان است' : '$figure تومان',
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerEnd,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                figure,
                maxLines: 1,
                style: sadafText(
                  size,
                  FontWeight.w800,
                  color ?? SadafColor.ink,
                ),
              ),
              if (unit) ...[
                const SizedBox(width: 4),
                Text(
                  'تومان',
                  style: sadafText(
                    SadafType.cap,
                    FontWeight.w500,
                    color ?? SadafColor.ink2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Transaction row (C01 recent / C04 list / account page):
/// direction icon in a soft box, title, caption, signed figure.
/// Tap pulses 1→1.03→1 for 180ms while the sheet rises
/// (MOTION.md #6); reduced motion opens instantly.
class SadafTxRow extends StatefulWidget {
  const SadafTxRow({
    super.key,
    required this.title,
    required this.caption,
    required this.signedRial,
    required this.isCredit,
    this.isInternal = false,
    this.hidden = false,
    this.onTap,
  });
  final String title;
  final String caption;
  final int signedRial;
  final bool isCredit;
  final bool isInternal;
  final bool hidden;
  final VoidCallback? onTap;
  @override
  State<SadafTxRow> createState() => _SadafTxRowState();
}

class _SadafTxRowState extends State<SadafTxRow> {
  bool _pulse = false;

  Future<void> _tap() async {
    final open = widget.onTap;
    if (open == null) return;
    SadafHaptic.tick();
    if (sadafReduceMotion(context)) {
      open();
      return;
    }
    setState(() => _pulse = true);
    // Sheet rises while the row pulses; do not block input.
    open();
    await Future<void>.delayed(SadafEveryday.rowPulse);
    if (mounted) setState(() => _pulse = false);
  }

  @override
  Widget build(BuildContext context) {
    final icon = widget.isInternal
        ? Icons.swap_horiz
        : widget.isCredit
        ? Icons.arrow_downward
        : Icons.arrow_upward;
    final row = SadafRow(
      title: widget.title,
      caption: widget.caption,
      icon: icon,
      tone: widget.isCredit && !widget.isInternal
          ? SadafTone.pos
          : SadafTone.normal,
      trailing: SadafAmount(
        rial: widget.signedRial,
        hidden: widget.hidden,
        showPlus: widget.isCredit,
        color: widget.isCredit && !widget.isInternal
            ? SadafColor.pos
            : SadafColor.ink,
      ),
      onTap: widget.onTap == null ? null : _tap,
    );
    return AnimatedScale(
      scale: _pulse ? 1.03 : 1,
      duration: sadafDuration(context, SadafEveryday.rowPulse),
      curve: SadafMotionToken.easeOut,
      child: row,
    );
  }
}

/// Persian count with digits, e.g. «۵».
String faNum(int n) => toPersianDigits('$n');
