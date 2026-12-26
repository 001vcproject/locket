import 'package:flutter_test/flutter_test.dart';

import 'dart:math' as math;

import 'package:locket/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Sadaf tokens match tokens.json core values', () {
    expect(SadafColor.bg, const Color(0xFFEEF1F8));
    expect(SadafColor.accent, const Color(0xFF2148C9));
    expect(SadafColor.ink, const Color(0xFF10152A));
    expect(SadafType.body, 15);
    expect(SadafType.hero, 36);
    expect(SadafSpace.s4, 16);
    expect(SadafSize.tap, 48);
    expect(SadafSize.tab, 68);
    expect(SadafRadius.sheet, 40);
    expect(SadafColor.bankGradients.length, 6);
  });
  test('glass intensity and fallbacks', () {
    expect(SadafGlass.forIntensity(0).navAlpha, closeTo(0.66, 0.001));
    expect(SadafGlass.forIntensity(100).navAlpha, closeTo(0.92, 0.001));
    expect(SadafGlass.forIntensity(50).sheetAlpha, closeTo(0.88, 0.001));
    expect(SadafGlass.reduceTransparency.blurNav, 0);
    expect(SadafGlass.lowPerformance.blurSheet, 0);
  });
  test('on-colour and text tokens pass WCAG AA (>=4.5:1)', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    Color over(Color fg, Color bg) => Color.alphaBlend(fg, bg);
    final pairs = <String, (Color, Color)>{
      'on/accent': (SadafColor.on, SadafColor.accent),
      'on/pos': (SadafColor.on, SadafColor.pos),
      'on/neg': (SadafColor.on, SadafColor.neg),
      'on/warn': (SadafColor.on, SadafColor.warn),
      'on/ink': (SadafColor.on, SadafColor.ink),
      'ink/bg': (SadafColor.ink, SadafColor.bg),
      'ink2/bg': (SadafColor.ink2, SadafColor.bg),
      'ink/row': (SadafColor.ink, SadafColor.row),
      'ink2/row': (SadafColor.ink2, SadafColor.row),
      'accentText/bg': (SadafColor.accentText, SadafColor.bg),
      'accent/bg': (SadafColor.accent, SadafColor.bg),
      'pos/bg': (SadafColor.pos, SadafColor.bg),
      'neg/bg': (SadafColor.neg, SadafColor.bg),
      'warn/bg': (SadafColor.warn, SadafColor.bg),
      // Semantic text on its soft tint composited over bg (worst case).
      'accentText/accentSoft': (
        SadafColor.accentText,
        over(SadafColor.accentSoft, SadafColor.bg),
      ),
      'pos/posSoft': (SadafColor.pos, over(SadafColor.posSoft, SadafColor.bg)),
      'neg/negSoft': (SadafColor.neg, over(SadafColor.negSoft, SadafColor.bg)),
      'warn/warnSoft': (
        SadafColor.warn,
        over(SadafColor.warnSoft, SadafColor.bg),
      ),
      // Legacy names still used by unmigrated screens.
      'textDisabled/surface': (SadafColor.disabled, SadafColor.white),
      'textDisabled/canvas': (SadafColor.disabled, SadafColor.bg),
      'textSecondary/canvas': (SadafColor.ink2, SadafColor.bg),
    };
    for (final e in pairs.entries) {
      expect(
        ratio(e.value.$1, e.value.$2),
        greaterThanOrEqualTo(4.5),
        reason: e.key,
      );
    }
    // White text on the light end of every bank gradient.
    for (final g in SadafColor.bankGradients) {
      expect(ratio(SadafColor.on, g.first), greaterThanOrEqualTo(4.5));
    }
  });
  testWidgets('ambient paints at phone size', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: SadafAmbient(child: SizedBox.expand())),
    );
    expect(find.byType(SadafAmbient), findsOneWidget);
  });
}
