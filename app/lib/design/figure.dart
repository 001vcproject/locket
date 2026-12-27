// Sadaf digit roll (MOTION.md #4). Phase 2 Stage 4 (R-092).
// Each digit column translates 1.3em per step on the digit
// spring; only changed digits move. Separators and signs are
// static. Reduced motion: the new figure appears instantly.
// The figure string always comes from real money formatting
// (integer Toman, Persian digits); no sample data here.
import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'tokens.dart';

const _persianZero = 0x06F0; // ۰

int? _digitValue(String ch) {
  if (ch.length != 1) return null;
  final code = ch.codeUnitAt(0);
  if (code >= _persianZero && code <= _persianZero + 9) {
    return code - _persianZero;
  }
  if (code >= 0x30 && code <= 0x39) return code - 0x30;
  return null;
}

class SadafDigitRoll extends StatefulWidget {
  const SadafDigitRoll({
    super.key,
    required this.figure,
    this.fontSize = SadafType.hero,
    this.fontWeight = FontWeight.w800,
    this.color = SadafColor.ink,
  });

  /// Formatted figure, e.g. from formatToman (isolates stripped
  /// here). Rendered LTR internally, as numbers read.
  final String figure;
  final double fontSize;
  final FontWeight fontWeight;
  final Color color;

  @override
  State<SadafDigitRoll> createState() => _SadafDigitRollState();
}

class _SadafDigitRollState extends State<SadafDigitRoll>
    with TickerProviderStateMixin {
  /// One spring per digit position, keyed from the right so a
  /// growing figure keeps its existing columns rolling.
  final Map<int, SadafSpringValue> _columns = {};

  String get _clean => widget.figure.replaceAll(RegExp('[\u2066\u2069]'), '');

  SadafSpringValue _column(int fromRight, int digit, bool reduce) {
    return _columns.putIfAbsent(
      fromRight,
      () => SadafSpringValue(
        vsync: this,
        initial: digit.toDouble(),
        spring: SadafSpring.digit,
        reduceMotion: reduce,
      ),
    );
  }

  @override
  void dispose() {
    for (final column in _columns.values) {
      column.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = sadafReduceMotion(context);
    final chars = _clean.split('');
    // Audit H3: measure and size cells with the active text
    // scaler, or large-text settings clip/overlap the digits.
    final scaler = MediaQuery.textScalerOf(context);
    final scaledFont = scaler.scale(widget.fontSize);
    final cell = scaledFont * 1.3;
    final style = SadafType.style(
      widget.fontSize,
      widget.fontWeight,
      color: widget.color,
      height: 1.3,
    );
    // Fixed digit cell width = the WIDEST Persian digit, not
    // just ۰: sizing to ۰ clipped wider digits (۲/۴/۸) at the
    // cell edges and made the hero figure look thin/distorted
    // on the owner's phone (R-093).
    final digitWidths = <double>[];
    var cellWidth = 0.0;
    for (var d = 0; d <= 9; d++) {
      final painter = TextPainter(
        text: TextSpan(
          text: String.fromCharCode(_persianZero + d),
          style: style,
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      digitWidths.add(painter.width);
      if (painter.width > cellWidth) cellWidth = painter.width;
      painter.dispose();
    }
    cellWidth += 2; // widest digit + breathing room
    var fromRight = 0;
    final digitCount = chars.where((c) => _digitValue(c) != null).length;
    final children = <Widget>[];
    for (final ch in chars) {
      final digit = _digitValue(ch);
      if (digit == null) {
        children.add(Text(ch, style: style));
        continue;
      }
      final key = digitCount - 1 - fromRight;
      fromRight++;
      final column = _column(key, digit, reduce);
      column.reduceMotion = reduce;
      if (column.value != digit) {
        // Only changed digits move (MOTION.md #4); the spring
        // starts after this frame so build stays pure.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && column.value != digit) {
            column.animateTo(digit.toDouble());
          }
        });
      }
      // Natural width of THIS digit (R-093): a uniform widest-
      // digit cell spaced the figure out unreadably, a ۰-width
      // cell clipped wider digits. Clip vertically only so
      // wider digits passing through the roll are not cut.
      final ownWidth = digitWidths[digit] + 1;
      children.add(
        ClipRect(
          clipper: const _VerticalClipper(),
          child: SizedBox(
            width: ownWidth,
            height: cell,
            child: AnimatedBuilder(
              animation: column,
              builder: (context, _) => OverflowBox(
                minWidth: cellWidth,
                maxWidth: cellWidth,
                minHeight: cell * 10,
                maxHeight: cell * 10,
                alignment: Alignment.topCenter,
                child: Transform.translate(
                  offset: Offset(0, -column.value * cell),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var d = 0; d <= 9; d++)
                        SizedBox(
                          height: cell,
                          child: Center(
                            child: Text(
                              String.fromCharCode(_persianZero + d),
                              style: style.copyWith(height: 1.0),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    // Prune columns of a figure that shrank.
    _columns.removeWhere((key, column) {
      if (key < digitCount) return false;
      column.dispose();
      return true;
    });
    return Semantics(
      label: _clean,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      ),
    );
  }
}

/// Clips top/bottom (the roll window) but lets glyphs use
/// their full natural width horizontally.
class _VerticalClipper extends CustomClipper<Rect> {
  const _VerticalClipper();

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(-size.width, 0, size.width * 3, size.height);

  @override
  bool shouldReclip(_VerticalClipper oldClipper) => false;
}
