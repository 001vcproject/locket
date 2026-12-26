import 'package:flutter_test/flutter_test.dart';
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
