// Sadaf entry pieces (Stage 8, R-092): the locket emblem and the
// "locket opens" unlock motion (MOTION.md row 1). UI only; PIN,
// fingerprint and lockout logic stay in features/lock.dart.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// The Sadaf emblem: glass disc, thick accent ring, lock glyph.
/// [open] 0..1 rotates the two halves around their outer edges
/// (hinge) for the unlock motion; 0 is the closed emblem.
class SadafEmblem extends StatelessWidget {
  const SadafEmblem({super.key, this.size = SadafSize.emblem, this.open = 0});

  final double size;
  final double open;

  Widget _half({required bool left}) {
    // Each half is the full disc clipped to its side, hinged at the
    // outer edge, rotating away (rotateY to -/+95 degrees).
    final angle = open * 95 * math.pi / 180 * (left ? -1 : 1);
    return Transform(
      alignment: left ? Alignment.centerLeft : Alignment.centerRight,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 1 / 600) // perspective 600 (MOTION.md)
        ..rotateY(angle),
      child: ClipRect(
        clipper: _HalfClipper(left: left),
        child: _disc(),
      ),
    );
  }

  Widget _disc() => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: SadafColor.surface,
      border: Border.all(color: SadafColor.accent, width: size * 0.045),
      boxShadow: const [SadafShadow.float],
    ),
    child: Icon(
      Icons.lock_outline,
      size: size * 0.34,
      color: SadafColor.accentText,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (open <= 0) return _disc();
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          // Inner face fades in as the halves swing open.
          Opacity(
            opacity: open.clamp(0, 1),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: SadafColor.accentSoft,
              ),
            ),
          ),
          _half(left: true),
          _half(left: false),
        ],
      ),
    );
  }
}

class _HalfClipper extends CustomClipper<Rect> {
  const _HalfClipper({required this.left});
  final bool left;
  @override
  Rect getClip(Size size) => left
      ? Rect.fromLTWH(0, 0, size.width / 2, size.height)
      : Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height);
  @override
  bool shouldReclip(_HalfClipper old) => old.left != left;
}

/// Route that plays "locket opens" over the destination: the emblem
/// halves hinge open, then (after 180 ms) a circular hole grows
/// from the emblem centre to radius 900 revealing the destination.
/// Reduced motion cuts straight to the destination.
class SadafLocketOpensRoute extends PageRouteBuilder<void> {
  SadafLocketOpensRoute({required WidgetBuilder builder})
    : super(
        pageBuilder: (context, animation, secondary) => builder(context),
        transitionDuration: const Duration(milliseconds: 900),
        reverseTransitionDuration: Duration.zero,
        transitionsBuilder: (context, animation, secondary, child) {
          if (MediaQuery.disableAnimationsOf(context)) return child;
          return AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final t = animation.value;
              if (t >= 1) return child;
              final hinge = Curves.easeOut.transform(
                (t / 0.45).clamp(0.0, 1.0),
              );
              final holeT = ((t * 900 - 180) / 620).clamp(0.0, 1.0);
              final size = MediaQuery.sizeOf(context);
              // Emblem centre on the lock page (approx. layout).
              final centre = Offset(size.width / 2, size.height * 0.24);
              // Audit M1: radius reaches the farthest corner at
              // any window size, so corners never pop at the end.
              final maxRadius = [
                centre.distance,
                (centre - Offset(size.width, 0)).distance,
                (centre - Offset(0, size.height)).distance,
                (centre - Offset(size.width, size.height)).distance,
              ].reduce((a, b) => a > b ? a : b);
              final hole = Curves.easeOutCubic.transform(holeT) * maxRadius;
              return Stack(
                fit: StackFit.expand,
                children: [
                  child,
                  IgnorePointer(
                    child: ClipPath(
                      clipper: _HoleClipper(centre: centre, radius: hole),
                      child: SadafAmbient(
                        child: Align(
                          alignment: const Alignment(0, -0.52),
                          child: SadafEmblem(open: hinge),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      );
}

/// Clips away a growing circle (the hole) from the lock layer.
class _HoleClipper extends CustomClipper<Path> {
  const _HoleClipper({required this.centre, required this.radius});
  final Offset centre;
  final double radius;
  @override
  Path getClip(Size size) {
    final path = Path()..addRect(Offset.zero & size);
    if (radius > 0) {
      path.addOval(Rect.fromCircle(center: centre, radius: radius));
      path.fillType = PathFillType.evenOdd;
    }
    return path;
  }

  @override
  bool shouldReclip(_HoleClipper old) =>
      old.radius != radius || old.centre != centre;
}
