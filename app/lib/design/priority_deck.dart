// Sadaf priority deck (H03, MOTION.md #7). Phase 2 Stage 4
// (R-092). Up to three cards visible, each deeper one +9px down
// and scale -.05; dragging the top card past 96px (or a 700px/s
// fling) sends it to the back with the deck spring, rotating
// x/28 degrees; the others move up in 220ms. Interruption rule:
// pointer down stops the spring, the card follows the finger
// 1:1, release springs from the finger velocity. Reduced
// motion: instant reorder. Items come from real attention
// counters; this widget holds no sample data.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/money.dart' show toPersianDigits;
import 'components.dart';
import 'motion.dart';
import 'tokens.dart';

class SadafDeckItem {
  const SadafDeckItem({
    required this.icon,
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });
  final IconData icon;
  final SadafTone tone;
  final String title;
  final String subtitle;

  /// Pill action on the card (بررسی / بازبینی / دیدن in the
  /// prototype); tapping the card body does the same.
  final String actionLabel;
  final VoidCallback onAction;
}

class SadafPriorityDeck extends StatefulWidget {
  const SadafPriorityDeck({super.key, required this.items});
  final List<SadafDeckItem> items;

  @override
  State<SadafPriorityDeck> createState() => _SadafPriorityDeckState();
}

class _SadafPriorityDeckState extends State<SadafPriorityDeck>
    with SingleTickerProviderStateMixin {
  /// Display order of item indexes; first is the top card.
  late List<int> _order;
  late final SadafSpringValue _dx = SadafSpringValue(
    vsync: this,
    initial: 0,
    spring: SadafSpring.deck,
  );
  bool _flinging = false;

  @override
  void initState() {
    super.initState();
    _order = [for (var i = 0; i < widget.items.length; i++) i];
    _dx.addListener(_onDx);
  }

  @override
  void didUpdateWidget(SadafPriorityDeck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items.length != widget.items.length) {
      _order = [for (var i = 0; i < widget.items.length; i++) i];
      _dx.jumpTo(0);
      _flinging = false;
    }
  }

  @override
  void dispose() {
    _dx.removeListener(_onDx);
    _dx.dispose();
    super.dispose();
  }

  void _onDx() {
    if (!mounted) return;
    // Fling finished: the top card is off-screen, move it to
    // the back and reset for the new top card.
    if (_flinging && !_dx.isAnimating) {
      _flinging = false;
      setState(() {
        _order = [..._order.skip(1), _order.first];
        _dx.jumpTo(0);
      });
      return;
    }
    setState(() {});
  }

  void _next({double velocity = 0, double direction = -1}) {
    if (_order.length < 2) return;
    SadafHaptic.tap();
    if (sadafReduceMotion(context)) {
      setState(() => _order = [..._order.skip(1), _order.first]);
      return;
    }
    _flinging = true;
    // Audit H5: fling fully off-screen at any width (desktop
    // content cap is wider than the old fixed 440px).
    final width = MediaQuery.sizeOf(context).width;
    _dx.animateTo((width + 80) * direction, velocity: velocity);
  }

  void _dragEnd(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond.dx;
    if (_order.length > 1 &&
        (_dx.value.abs() >= SadafGesture.deckPx ||
            velocity.abs() >= SadafGesture.deckVelocity)) {
      _next(
        velocity: velocity,
        direction: (_dx.value != 0 ? _dx.value : velocity).sign,
      );
    } else {
      _dx.animateTo(0, velocity: velocity);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    if (items.isEmpty) return const SizedBox.shrink();
    _dx.reduceMotion = sadafReduceMotion(context);
    final reduce = _dx.reduceMotion;
    final visible = _order.take(3).toList();
    // Position of the top card in the original priority order,
    // for the «۱ از ۵» counter.
    final counter =
        '${toPersianDigits('${_order.first + 1}')} از '
        '${toPersianDigits('${items.length}')} · بکش برای مورد بعدی';
    return SizedBox(
      height: SadafSize.deck,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var depth = visible.length - 1; depth >= 0; depth--)
            _cardAt(depth, items[visible[depth]], counter, reduce),
        ],
      ),
    );
  }

  Widget _cardAt(int depth, SadafDeckItem item, String counter, bool reduce) {
    final isTop = depth == 0;
    final dx = isTop ? _dx.value : 0.0;
    return AnimatedPositioned(
      key: ValueKey('deck-${item.title}'),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
      curve: SadafMotionToken.easeOut,
      top: depth * 9.0,
      left: depth * 10.0,
      right: depth * 10.0,
      child: Transform.translate(
        offset: Offset(dx, 0),
        child: Transform.rotate(
          angle: isTop ? dx / 28 * math.pi / 180 : 0,
          child: Transform.scale(
            scale: 1 - depth * 0.05,
            alignment: Alignment.topCenter,
            child: GestureDetector(
              onHorizontalDragStart: isTop
                  ? (_) {
                      // Audit H5: grabbing mid-fling cancels the
                      // fling instead of sending the card to back.
                      _flinging = false;
                      _dx.stop();
                    }
                  : null,
              onHorizontalDragUpdate: isTop
                  ? (d) => _dx.jumpTo(_dx.value + d.delta.dx)
                  : null,
              onHorizontalDragEnd: isTop ? _dragEnd : null,
              onHorizontalDragCancel: isTop ? () => _dx.animateTo(0) : null,
              child: _DeckCard(
                item: item,
                counter: isTop && widget.items.length > 1 ? counter : null,
                onCounterTap: isTop ? () => _next() : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DeckCard extends StatelessWidget {
  const _DeckCard({required this.item, this.counter, this.onCounterTap});
  final SadafDeckItem item;
  final String? counter;
  final VoidCallback? onCounterTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (item.tone) {
      SadafTone.normal => (SadafColor.accentSoft, SadafColor.accentText),
      SadafTone.pos => (SadafColor.posSoft, SadafColor.pos),
      SadafTone.neg => (SadafColor.negSoft, SadafColor.neg),
      SadafTone.warn => (SadafColor.warnSoft, SadafColor.warn),
    };
    return Semantics(
      button: true,
      label: '${item.title}، ${item.subtitle}',
      child: GestureDetector(
        onTap: item.onAction,
        child: Container(
          height: SadafSize.deck - 18,
          padding: const EdgeInsets.fromLTRB(
            SadafSpace.s4,
            SadafSpace.s3,
            SadafSpace.s4,
            SadafSpace.s3,
          ),
          decoration: BoxDecoration(
            color: SadafColor.surface.withValues(alpha: 1),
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
                  Container(
                    width: SadafSize.icoBox,
                    height: SadafSize.icoBox,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(SadafRadius.md),
                    ),
                    child: Icon(item.icon, size: SadafSize.icon, color: fg),
                  ),
                  const SizedBox(width: SadafSpace.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SadafType.style(
                            SadafType.body,
                            FontWeight.w700,
                            color: SadafColor.ink,
                          ),
                        ),
                        Text(
                          item.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SadafType.style(
                            SadafType.sm,
                            FontWeight.w400,
                            color: SadafColor.ink2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  if (counter != null)
                    Expanded(
                      child: SadafPressable(
                        onTap: onCounterTap,
                        semanticLabel: 'مورد بعدی',
                        child: Container(
                          constraints: const BoxConstraints(
                            minHeight: 44, // +focus padding = 48 target
                          ),
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            counter!,
                            style: SadafType.style(
                              SadafType.cap,
                              FontWeight.w500,
                              color: SadafColor.ink2,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    const Spacer(),
                  SadafPressable(
                    onTap: item.onAction,
                    semanticLabel: item.actionLabel,
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: 44, // +focus padding = 48 target
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: SadafSpace.s5,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: SadafColor.accent,
                        borderRadius: BorderRadius.circular(SadafRadius.pill),
                      ),
                      child: Text(
                        item.actionLabel,
                        style: SadafType.style(
                          SadafType.body,
                          FontWeight.w700,
                          color: SadafColor.on,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
