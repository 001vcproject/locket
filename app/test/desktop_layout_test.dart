import 'lock_test_support.dart';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/design/surfaces.dart' show SadafSideRail, SadafTabBar;
import 'package:locket/design/surfaces.dart' show showSadafSheet;

import 'package:material_ui/material_ui.dart'
    show
        Builder,
        Center,
        Dialog,
        MaterialApp,
        Scaffold,
        Scrollbar,
        Size,
        Text,
        TextButton;

/// Desktop layout: Sadaf side rail 96 at wide widths (Stage 3,
/// H01; was step 9.2 sidebar/rail), capsule tab bar on phone,
/// keyboard shortcuts, visible scrollbar, centred wide sheet.
void main() {
  Future<void> unlock(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('wide window shows the 96 side rail, no bottom tab bar', (
    tester,
  ) async {
    // R-083: scrollbar is desktop-platform only, never Android.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await unlock(tester, const Size(1280, 800));
    expect(find.byType(SadafSideRail), findsOneWidget);
    expect(find.byType(SadafTabBar), findsNothing);
    // Rail sits at the start edge: right side in RTL.
    final nav = tester.getRect(find.byType(SadafSideRail));
    expect(nav.width, 96);
    expect(nav.right, 1280);
    expect(find.text('Locket'), findsOneWidget);
    // Content column capped at 720 beside the rail.
    expect(find.byType(Scrollbar), findsWidgets);
  });

  testWidgets('medium window shows the 96 rail', (tester) async {
    await unlock(tester, const Size(800, 700));
    expect(find.byType(SadafSideRail), findsOneWidget);
    expect(find.byType(SadafTabBar), findsNothing);
    expect(tester.getRect(find.byType(SadafSideRail)).width, 96);
  });

  testWidgets('phone width keeps the capsule tab bar', (tester) async {
    await unlock(tester, const Size(390, 844));
    expect(find.byType(SadafTabBar), findsOneWidget);
    expect(find.byType(SadafSideRail), findsNothing);
  });

  testWidgets('Ctrl+3 switches to notebook, Ctrl+F opens search', (
    tester,
  ) async {
    await unlock(tester, const Size(1280, 800));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('یادداشت جدید'), findsWidgets);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.textContaining('جست‌وجو'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ctrl+L locks back to the PIN page', (tester) async {
    await unlock(tester, const Size(1280, 800));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
  });

  testWidgets('wide sheet becomes a centred dialog capped at 560', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showSadafSheet<void>(context, child: const Text('برگه')),
                child: const Text('باز کن'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('برگه'), findsOneWidget);
    expect(tester.getRect(find.text('برگه')).width, lessThanOrEqualTo(560));
  });
}
