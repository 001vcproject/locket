// G01 loading skeleton / error / empty states (R-092 Stage 2).
import 'package:material_ui/material_ui.dart';

import 'components.dart';
import 'tokens.dart';

TextStyle _t(double s, FontWeight w, Color c) =>
    SadafType.style(s, w, color: c);

/// Skeleton: 64-high radius-14 bars, 8 apart, shimmer 1200ms
/// right to left; static under reduce motion.
class SadafSkeleton extends StatefulWidget {
  const SadafSkeleton({super.key, this.bars = 4, this.barHeight = 64});
  final int bars;

  /// Bar height; 64 per COMPONENTS.md, taller on Home (H02
  /// loading state bars match the hero/deck blocks).
  final double barHeight;
  @override
  State<SadafSkeleton> createState() => _SadafSkeletonState();
}

class _SadafSkeletonState extends State<SadafSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'در حال بارگذاری',
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Column(
        children: [
          for (var i = 0; i < widget.bars; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Container(
              height: widget.barHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(SadafRadius.md),
                gradient: LinearGradient(
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                  colors: const [
                    SadafColor.skel,
                    Color(0x1A1E2A5A),
                    SadafColor.skel,
                  ],
                  stops: [
                    (_c.value - 0.3).clamp(0, 1),
                    _c.value.clamp(0, 1),
                    (_c.value + 0.3).clamp(0, 1),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class SadafEmptyState extends StatelessWidget {
  const SadafEmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: SadafColor.accentSoft,
              borderRadius: BorderRadius.circular(30),
            ),
            child: Icon(icon, size: 34, color: SadafColor.accentText),
          ),
          const SizedBox(height: SadafSpace.s4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: _t(SadafType.body, FontWeight.w500, SadafColor.ink2),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: SadafSpace.s4),
            SadafButton(label: actionLabel!, onTap: onAction),
          ],
        ],
      ),
    ),
  );
}

class SadafErrorState extends StatelessWidget {
  const SadafErrorState({super.key, required this.onRetry, this.message});
  final VoidCallback onRetry;
  final String? message;
  @override
  Widget build(BuildContext context) => SadafEmptyState(
    icon: Icons.cloud_off_outlined,
    message: message ?? 'داده‌ها خوانده نشد.',
    actionLabel: 'دوباره تلاش کنید',
    onAction: onRetry,
  );
}
