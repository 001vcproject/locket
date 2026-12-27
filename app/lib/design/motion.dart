// Sadaf motion core. Phase 2 Stage 3 (R-092), MOTION.md.
//
// One integrator for the whole app: SpringSimulation driven by an
// unbounded AnimationController. Interruption rule for every
// gesture: on pointer down stop the simulation, keep the current
// value, follow the finger 1:1, on release start a new simulation
// from that value with the finger velocity (see SadafSpringValue).
//
// Only transform and opacity animate (no layout work per frame,
// no blur in motion). Every helper collapses to an instant change
// under reduce motion (MediaQuery.disableAnimations, which
// main.dart merges with the Settings toggle and accessible
// navigation). No motion blocks input: PIN entry, tab changes and
// copy respond on the first frame.
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The nine springs of MOTION.md, exact mass/stiffness/damping.
abstract final class SadafSpring {
  static const press = SpringDescription(mass: 1, stiffness: 600, damping: 38);
  static const lens = SpringDescription(mass: 1, stiffness: 380, damping: 30);
  static const sheet = SpringDescription(mass: 1, stiffness: 320, damping: 32);
  static const card = SpringDescription(mass: 1, stiffness: 260, damping: 26);
  static const morph = SpringDescription(mass: 1, stiffness: 300, damping: 31);
  static const digit = SpringDescription(mass: 1, stiffness: 210, damping: 24);
  static const deck = SpringDescription(mass: 1, stiffness: 280, damping: 24);
  static const frost = SpringDescription(mass: 1, stiffness: 180, damping: 26);
  static const hinge = SpringDescription(
    mass: 1.1,
    stiffness: 170,
    damping: 19,
  );

  static const all = <String, SpringDescription>{
    'press': press,
    'lens': lens,
    'sheet': sheet,
    'card': card,
    'morph': morph,
    'digit': digit,
    'deck': deck,
    'frost': frost,
    'hinge': hinge,
  };
}

/// Gesture thresholds of MOTION.md (logical pixels / px per second).
abstract final class SadafGesture {
  static const slop = 8.0;
  static const sheetDismissPx = 120.0;
  static const sheetDismissVelocity = 700.0;
  static const deckPx = 96.0;
  static const deckVelocity = 700.0;
  static const rowSwipePx = 96.0;
  static const pullRefreshPx = 72.0;
  static const pullResistance = 2.2;
  static const sheetUpResistance = 4.0;
  static const cardFanVelocity = 700.0;

  /// Card fan drag: 1.6 px of finger travel per percent open.
  static const cardFanPxPerPercent = 1.6;
}

/// Everyday-motion durations of MOTION.md.
abstract final class SadafEveryday {
  /// Push page: opaque sheet slides in from the left (RTL).
  static const push = Duration(milliseconds: 300);

  /// Tab change: sequential fade-through (out, then in).
  static const tabFade = Duration(milliseconds: 220);

  /// Segmented thumb.
  static const segmented = Duration(milliseconds: 380);

  /// Add button hide/show.
  static const addButton = Duration(milliseconds: 220);

  /// Skeleton shimmer period.
  static const shimmer = Duration(milliseconds: 1200);

  /// Row pulse before its sheet rises (motion 6).
  static const rowPulse = Duration(milliseconds: 180);
}

bool sadafReduceMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

/// [duration], or zero under reduce motion.
Duration sadafDuration(BuildContext context, Duration duration) =>
    sadafReduceMotion(context) ? Duration.zero : duration;

/// A single spring-driven value with the MOTION.md interruption
/// rule built in. The owner creates it with a TickerProvider,
/// calls [animateTo] for programmatic motion, and for gestures:
/// [stop] on pointer down (value freezes where it is), [jumpTo]
/// while the finger moves (1:1), [animateTo] with the release
/// velocity on pointer up. Under reduce motion every call lands
/// instantly on the target (the reduced variant of every motion).
class SadafSpringValue extends ChangeNotifier {
  SadafSpringValue({
    required TickerProvider vsync,
    required double initial,
    this.spring = SadafSpring.card,
    this.reduceMotion = false,
  }) : _controller = AnimationController.unbounded(
         vsync: vsync,
         value: initial,
       ) {
    _controller.addListener(notifyListeners);
  }

  final AnimationController _controller;
  SpringDescription spring;
  bool reduceMotion;

  double get value => _controller.value;
  double get velocity => _controller.velocity;
  bool get isAnimating => _controller.isAnimating;

  /// Spring from the current value (and current velocity unless
  /// [velocity] is given, e.g. the finger's release velocity).
  void animateTo(double target, {SpringDescription? spring, double? velocity}) {
    if (reduceMotion) {
      jumpTo(target);
      return;
    }
    _controller.animateWith(
      SpringSimulation(
        spring ?? this.spring,
        _controller.value,
        target,
        velocity ?? _controller.velocity,
        // MOTION.md rest condition: |x-target| < .05, |v| < .05.
        tolerance: const Tolerance(distance: 0.05, velocity: 0.05),
        // Audit M5: land exactly on the target so digit columns
        // rest aligned and do not re-animate on every rebuild.
        snapToEnd: true,
      ),
    );
  }

  /// Pointer down: stop the simulation, keep the current value.
  void stop() => _controller.stop();

  /// Finger following / reduced motion: set the value directly.
  void jumpTo(double value) {
    _controller.stop();
    _controller.value = value;
  }

  @override
  void dispose() {
    _controller.removeListener(notifyListeners);
    _controller.dispose();
    super.dispose();
  }
}

/// Haptic ticks of MOTION.md. No-ops on Windows by platform.
abstract final class SadafHaptic {
  static void tick() => HapticFeedback.selectionClick();
  static void tap() => HapticFeedback.lightImpact();
  static void success() => HapticFeedback.mediumImpact();
}

/// Owns a [CurvedAnimation] and disposes it with the widget
/// (audit M2: creating one in a transition builder leaks a
/// status listener on the parent animation every rebuild).
class SadafCurvedBuilder extends StatefulWidget {
  const SadafCurvedBuilder({
    super.key,
    required this.parent,
    required this.curve,
    this.reverseCurve,
    this.extra,
    required this.builder,
    this.child,
  });
  final Animation<double> parent;
  final Curve curve;
  final Curve? reverseCurve;
  final Listenable? extra;
  final Widget Function(BuildContext context, double value, Widget? child)
  builder;
  final Widget? child;
  @override
  State<SadafCurvedBuilder> createState() => _SadafCurvedBuilderState();
}

class _SadafCurvedBuilderState extends State<SadafCurvedBuilder> {
  late CurvedAnimation _curved;

  @override
  void initState() {
    super.initState();
    _curved = CurvedAnimation(
      parent: widget.parent,
      curve: widget.curve,
      reverseCurve: widget.reverseCurve,
    );
  }

  @override
  void didUpdateWidget(SadafCurvedBuilder old) {
    super.didUpdateWidget(old);
    if (old.parent != widget.parent ||
        old.curve != widget.curve ||
        old.reverseCurve != widget.reverseCurve) {
      _curved.dispose();
      _curved = CurvedAnimation(
        parent: widget.parent,
        curve: widget.curve,
        reverseCurve: widget.reverseCurve,
      );
    }
  }

  @override
  void dispose() {
    _curved.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.extra == null
        ? _curved
        : Listenable.merge([_curved, widget.extra!]),
    builder: (context, child) => widget.builder(context, _curved.value, child),
    child: widget.child,
  );
}

/// Push transition (everyday motion, R-094 part 3): the page is
/// an opaque sheet that slides in from the left over 300ms
/// (RTL push, iOS character); popping slides it back out,
/// revealing the page underneath. No fade: pages paint
/// transparent scaffolds over the shared ambient background in
/// main.dart, so the old 40px + fade transition let the
/// previous page (and the shell tab bar) ghost through the
/// incoming page, texts colliding mid-transition. The sheet
/// therefore carries its own opaque ambient backdrop, covers
/// the tab bar as it arrives, and the covered page only dims
/// slightly in the strip still uncovered. Transform only.
/// Reduced: instant.
class SadafPageTransitions extends PageTransitionsBuilder {
  const SadafPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    // Audit R-096 L-11: reduced motion must not return the bare
    // transparent-scaffold child -- for the whole route duration
    // the page underneath showed through. Same tree shape, but
    // t pinned at 1 so the opaque ambient sheet covers at once
    // (a cut, no slide) and page state survives a toggle.
    final reduce = sadafReduceMotion(context);
    return SadafCurvedBuilder(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
      extra: secondaryAnimation,
      builder: (context, curvedValue, child) {
        final t = reduce ? 1.0 : curvedValue.clamp(0.0, 1.0);
        final covered = reduce ? 0.0 : secondaryAnimation.value.clamp(0.0, 1.0);
        final width = MediaQuery.sizeOf(context).width;
        return Transform.translate(
          offset: Offset(-width * (1 - t), 0),
          child: DecoratedBox(
            // Soft leading-edge shadow separates the sheet from
            // the page it covers; at rest it falls off-screen.
            decoration: const BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Color(0x2E10152A),
                  blurRadius: 24,
                  offset: Offset(8, 0),
                ),
              ],
            ),
            child: SadafAmbient(
              key: const ValueKey('sadaf-route-backdrop'),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child!,
                  if (covered > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: SadafColor.ink.withValues(
                            alpha: 0.08 * covered,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
      child: child,
    );
  }
}

/// A page route with the Sadaf push transition, for call sites
/// that build their own route instead of using the theme.
class SadafPageRoute<T> extends MaterialPageRoute<T> {
  SadafPageRoute({required super.builder, super.settings});

  @override
  Duration get transitionDuration => SadafEveryday.push;

  @override
  Duration get reverseTransitionDuration => SadafEveryday.push;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => const SadafPageTransitions().buildTransitions(
    this,
    context,
    animation,
    secondaryAnimation,
    child,
  );
}

/// Global rect of [context]'s render box, for morph sources.
Rect? sadafRectOf(BuildContext? context) {
  final box = context?.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Add morph (MOTION.md row 8): the source rectangle (add
/// button) interpolates left/top/width/height/radius to full
/// screen with the morph spring shape, then content fades in
/// over 160 ms. Reverse shrinks back to the source. Reduced
/// motion: cut (instant), per MOTION.md.
class SadafAddMorphRoute<T> extends PageRouteBuilder<T> {
  SadafAddMorphRoute({required WidgetBuilder builder, this.sourceRect})
    : super(
        pageBuilder: (context, _, _) => builder(context),
        transitionDuration: const Duration(milliseconds: 460),
        reverseTransitionDuration: const Duration(milliseconds: 380),
        transitionsBuilder: (context, animation, _, child) {
          // Audit R-096 L-11: opaque ambient cover at once under
          // reduced motion; bare child ghosted the page below
          // for the full 460ms route duration.
          if (sadafReduceMotion(context)) {
            return SadafAmbient(
              key: const ValueKey('sadaf-route-backdrop'),
              child: child,
            );
          }
          final size = MediaQuery.sizeOf(context);
          final full = Offset.zero & size;
          final source =
              sourceRect ?? Rect.fromLTWH(20, size.height - 164, 64, 64);
          // Morph spring (300/31) shape approximated on the
          // route clock: fast start, soft settle, no overshoot
          // past full screen.
          return SadafCurvedBuilder(
            parent: animation,
            curve: const Cubic(0.33, 0.0, 0.2, 1.0),
            reverseCurve: const Cubic(0.55, 0.0, 0.85, 0.4),
            builder: (context, morphValue, _) {
              final t = morphValue.clamp(0.0, 1.0);
              final rect = Rect.lerp(source, full, t)!;
              final radius = (source.shortestSide / 2) * (1 - t);
              // Content fades in over the last 160 ms.
              final fade = ((t - 0.65) / 0.35).clamp(0.0, 1.0);
              return Stack(
                children: [
                  Positioned.fromRect(
                    rect: rect,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(radius),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Accent source surface, fading out as
                          // the page surface takes over.
                          ColoredBox(
                            color: Color.lerp(
                              const Color(0xFF2148C9),
                              const Color(0xFFEEF1F8),
                              t,
                            )!.withValues(alpha: 1 - fade * 0.5),
                          ),
                          // Page always lays out at full size;
                          // the morph rect only clips it, so no
                          // row overflows mid-animation.
                          OverflowBox(
                            alignment: Alignment.topLeft,
                            minWidth: size.width,
                            maxWidth: size.width,
                            minHeight: size.height,
                            maxHeight: size.height,
                            child: Opacity(opacity: fade, child: child),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );

  final Rect? sourceRect;
}
