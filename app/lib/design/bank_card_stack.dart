// Wallet card stack (C01), Sadaf Phase 2 Stage 5 (R-092).
// MOTION.md #3: collapsed peek 56, fanned peek 146, `card`
// spring; drag down fans (1.6px per percent, snaps at 50% or
// 700px/s), interruption rule applies, tap opens the account
// (the card morphs to the account page header via Hero in the
// owning screen). Reduced motion: fan jumps, tap cross-cuts.
import 'package:material_ui/material_ui.dart';

import '../core/money.dart' show toPersianDigits;
import 'components.dart';
import 'motion.dart';
import 'tokens.dart';

class SadafBankCardStack extends StatefulWidget {
  const SadafBankCardStack({
    super.key,
    required this.cards,
    required this.onTapCard,
    this.cardLabels = const [],
  });

  /// One 204-high bank card per account, top card first.
  final List<Widget> cards;
  final ValueChanged<int> onTapCard;

  /// Screen-reader label per card (bank name); falls back to a
  /// numbered generic label (audit R-096 L-13).
  final List<String> cardLabels;

  @override
  State<SadafBankCardStack> createState() => _SadafBankCardStackState();
}

class _SadafBankCardStackState extends State<SadafBankCardStack>
    with SingleTickerProviderStateMixin {
  /// Fan openness 0..100 (percent, per MOTION.md drag ratio).
  late final SadafSpringValue _fan = SadafSpringValue(
    vsync: this,
    initial: 0,
    spring: SadafSpring.card,
  );
  double _dragStartFan = 0;
  double _dragDy = 0;
  bool _dragging = false;

  @override
  void dispose() {
    _fan.dispose();
    super.dispose();
  }

  void _down(DragDownDetails _) {
    _fan.stop();
    _dragStartFan = _fan.value;
    _dragDy = 0;
    _dragging = false;
  }

  void _update(DragUpdateDetails d) {
    _dragDy += d.delta.dy;
    if (_dragDy.abs() > SadafGesture.slop) _dragging = true;
    if (!_dragging) return;
    // Finger follows 1:1 at 1.6px per percent.
    _fan.jumpTo(
      (_dragStartFan + _dragDy / SadafGesture.cardFanPxPerPercent).clamp(
        0,
        100,
      ),
    );
  }

  void _end(DragEndDetails d) {
    final vy = d.velocity.pixelsPerSecond.dy;
    final open =
        vy > SadafGesture.cardFanVelocity ||
        (vy > -SadafGesture.cardFanVelocity && _fan.value > 50);
    if (_dragging) SadafHaptic.tick();
    _fan.animateTo(
      open ? 100 : 0,
      velocity: vy / SadafGesture.cardFanPxPerPercent,
    );
    _dragging = false;
  }

  @override
  Widget build(BuildContext context) {
    _fan.reduceMotion = sadafReduceMotion(context);
    final n = widget.cards.length;
    if (n == 0) return const SizedBox.shrink();
    // Audit R-096 L-13: the fan drag gets a keyboard equivalent
    // (focus the stack, Enter toggles open/closed); each card
    // below is its own focusable tap target.
    return SadafTapTarget(
      semanticLabel: 'باز و بسته کردن کارت‌های بانکی',
      radius: SadafRadius.xl,
      excludeChildSemantics: false,
      onTap: () => _fan.animateTo(_fan.value > 50 ? 0 : 100),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragDown: _down,
        onVerticalDragUpdate: _update,
        onVerticalDragEnd: _end,
        onVerticalDragCancel: () => _fan.animateTo(_fan.value > 50 ? 100 : 0),
        child: AnimatedBuilder(
          animation: _fan,
          builder: (context, _) {
            final q = (_fan.value / 100).clamp(0.0, 1.0);
            final step = SadafSize.peek + (146 - SadafSize.peek) * q;
            return SizedBox(
              height: SadafSize.cardH + (n - 1) * step,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // First account peeks at the top; the last card
                  // is the front card, painted on top.
                  for (var i = 0; i < n; i++)
                    Positioned(
                      top: i * step,
                      left: 0,
                      right: 0,
                      child: RepaintBoundary(
                        child: SadafTapTarget(
                          semanticLabel: i < widget.cardLabels.length
                              ? widget.cardLabels[i]
                              : 'حساب بانکی ${toPersianDigits('${i + 1}')}',
                          radius: SadafRadius.xl,
                          onTap: () {
                            SadafHaptic.tap();
                            widget.onTapCard(i);
                          },
                          child: widget.cards[i],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
