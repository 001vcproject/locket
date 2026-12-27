// Sadaf (Pearl) design tokens, Stage 1 of Phase 2 (R-092).
// Source of truth: docs/design/redesign/tokens.json + DESIGN_SYSTEM.md.
// Values copied 1:1 from tokens.json "css"; fallbacks for reduce
// transparency / increased contrast / low performance included.
import 'package:material_ui/material_ui.dart';

abstract final class SadafColor {
  static const bg = Color(0xFFEEF1F8);
  static const amb1 = Color(0xFFFFAD84);
  static const amb2 = Color(0xFF7FAEFF);
  static const amb3 = Color(0xFF86E0C4);
  static const amb4 = Color(0xFFC4ADFF);
  static const ink = Color(0xFF10152A);
  static const ink2 = Color(0xFF333A52);
  static const ink3 = Color(0xFF4C5568); // R-096 L-25: AA on worst halo
  static const accent = Color(0xFF2148C9);
  static const accentText = Color(0xFF15308F);
  static const accentSoft = Color(0x1C2148C9);
  static const pos = Color(0xFF075C3C); // R-096 L-25
  static const posSoft = Color(0x1F075C3C);
  static const neg = Color(0xFFA8261D);
  static const negSoft = Color(0x1AA8261D);
  static const warn = Color(0xFF7A4B00);
  static const warnSoft = Color(0x29BE7D00);
  static const on = Color(0xFFFFFFFF);
  // Disabled text: same value as ink3 (R-096 L-25).
  static const disabled = Color(0xFF4C5568);
  static const white = Color(0xFFFFFFFF);
  static const line = Color(0x1A3C4664);
  static const field = Color(0xB8FFFFFF);
  static const fieldLine = Color(0x991E2A5A); // R-096 L-25: >=3:1 border
  static const track = Color(0x241E2A5A);
  static const skel = Color(0x141E2A5A);
  static const scrim = Color(0x570B1024);
  static const rim = Color(0xF2FFFFFF);
  static const edge = Color(0x211E2A5A);
  static const sheen = Color(0x8CFFFFFF);
  static const sheen2 = Color(0x47FFFFFF);
  static const surface = Color(0xDBFFFFFF);
  static const row = Color(0xFFFAFBFE);
  static const bankShine = Color(0x1FFFFFFF);
  static const bankGradients = <List<Color>>[
    [Color(0xFF1F4FB8), Color(0xFF0E2A6E)],
    [Color(0xFF8E1F4F), Color(0xFF4C0E2C)],
    [Color(0xFF0D6B61), Color(0xFF07413B)],
    [Color(0xFF6B3FA8), Color(0xFF361D63)],
    [Color(0xFF8A4B12), Color(0xFF4F2706)],
    [Color(0xFF3A4256), Color(0xFF171B27)],
  ];
}

abstract final class SadafType {
  static const family = 'Vazirmatn';
  static const cap = 12.0, sm = 13.0, body = 15.0, title = 17.0;
  static const h = 22.0, num = 24.0, hero = 36.0, tab = 11.0, badge = 10.0;
  static const lh = 1.6, lhTight = 1.3;
  static TextStyle style(
    double size,
    FontWeight w, {
    Color? color,
    double? height,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: w,
    color: color,
    height: height ?? lh,
    decoration: TextDecoration.none,
  );
}

abstract final class SadafSpace {
  static const s0 = 2.0, s1 = 4.0, s2 = 8.0, s3 = 12.0, s4 = 16.0;
  static const s5 = 20.0, s6 = 24.0, s8 = 32.0, s10 = 40.0, s12 = 48.0;
}

abstract final class SadafSize {
  static const tap = 48.0, btn = 52.0, chip = 40.0, row = 64.0;
  static const head = 56.0, tab = 68.0, lens = 56.0, cardH = 204.0;
  static const cardW = 358.0, deck = 156.0, peek = 56.0, key = 64.0;
  static const otp = 56.0, icon = 23.0, icoBox = 40.0, fab = 60.0;
  static const avatar = 48.0, emblem = 132.0, ring = 28.0, dot = 12.0;
  static const switchW = 48.0, switchH = 28.0, knob = 22.0, grab = 40.0;
}

abstract final class SadafRadius {
  static const xl = 30.0, lg = 22.0, md = 14.0, sm = 9.0;
  static const pill = 999.0, sheet = 40.0, phone = 48.0;
}

/// Glass material parameters; [intensity] is the owner setting 0..100
/// (default 50). Ranges from tokens.json glassIntensity.
class SadafGlass {
  const SadafGlass({
    this.navAlpha = 0.74,
    this.controlAlpha = 0.70,
    this.sheetAlpha = 0.86,
    this.heroAlpha = 0.52,
    this.blurNav = 24,
    this.blurControl = 20,
    this.blurSheet = 34,
    this.blurHero = 30,
    this.blurFrost = 12,
  });
  final double navAlpha, controlAlpha, sheetAlpha, heroAlpha;
  final double blurNav, blurControl, blurSheet, blurHero, blurFrost;

  factory SadafGlass.forIntensity(double intensity) {
    final t = (intensity.clamp(0, 100)) / 100;
    double lerp(double a, double b) => a + (b - a) * t;
    // tokens.json ranges: nav .66-.92, control .66-.90, sheet .80-.96,
    // hero .40-.78 (default 50 -> css values above, approx).
    return SadafGlass(
      navAlpha: lerp(0.66, 0.92),
      controlAlpha: lerp(0.66, 0.90),
      sheetAlpha: lerp(0.80, 0.96),
      heroAlpha: lerp(0.40, 0.78),
    );
  }
  static const reduceTransparency = SadafGlass(
    navAlpha: 1,
    controlAlpha: 1,
    sheetAlpha: 1,
    heroAlpha: 1,
    blurNav: 0,
    blurControl: 0,
    blurSheet: 0,
    blurHero: 0,
  );
  static const lowPerformance = SadafGlass(
    navAlpha: 0.96,
    controlAlpha: 0.94,
    sheetAlpha: 0.98,
    heroAlpha: 0.9,
    blurNav: 0,
    blurControl: 0,
    blurSheet: 0,
    blurHero: 0,
  );
}

abstract final class SadafShadow {
  static const float = BoxShadow(
    color: Color(0x4D1C285A),
    blurRadius: 34,
    offset: Offset(0, 14),
    spreadRadius: -14,
  );
  static const surface = BoxShadow(
    color: Color(0x401C2846),
    blurRadius: 20,
    offset: Offset(0, 8),
    spreadRadius: -14,
  );
  static const card = BoxShadow(
    color: Color(0x730A1432),
    blurRadius: 22,
    offset: Offset(0, -6),
    spreadRadius: -10,
  );
}

abstract final class SadafMotionToken {
  static const fast = Duration(milliseconds: 120);
  static const mid = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 380);
  static const easeOut = Cubic(0.2, 0.8, 0.2, 1);
  static const easePop = Cubic(0.3, 1.5, 0.5, 1);
  static const pressScale = 0.96;
}

/// Ambient pearl background: bg base with four soft colour halos
/// (amb1 peach, amb2 blue, amb3 mint, amb4 violet) so glass refracts.
class SadafAmbient extends StatelessWidget {
  const SadafAmbient({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const RepaintBoundary(child: CustomPaint(painter: _AmbientPainter())),
      child,
    ],
  );
}

class _AmbientPainter extends CustomPainter {
  const _AmbientPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = SadafColor.bg);
    void halo(Color c, Offset center, double r, double alpha) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            c.withValues(alpha: alpha),
            c.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: r));
      canvas.drawCircle(center, r, paint);
    }

    final w = size.width, h = size.height;
    halo(SadafColor.amb1, Offset(w * 0.08, h * 0.02), w * 0.85, 0.55);
    halo(SadafColor.amb2, Offset(w * 0.95, h * 0.10), w * 0.9, 0.50);
    halo(SadafColor.amb3, Offset(w * 0.85, h * 0.92), w * 0.85, 0.45);
    halo(SadafColor.amb4, Offset(w * 0.05, h * 0.75), w * 0.8, 0.40);
  }

  @override
  bool shouldRepaint(_AmbientPainter old) => false;
}
