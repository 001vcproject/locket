// Audit R-096 UI fixes: L-07, L-11, L-12, L-13, L-14, L-15,
// L-25, L-30 (error state widget).
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/motion.dart';
import 'package:locket/design/states.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/design/tokens.dart';
import 'package:locket/features/notebook/notebook_page.dart'
    show NoteFlushRegistry;
import 'package:locket/features/shell.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {bool reduceMotion = false}) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(body: child),
    ),
  ),
);

List<String> _semanticsLabels(WidgetTester tester) {
  final labels = <String>[];
  void visit(dynamic node) {
    final label = node.label as String;
    if (label.isNotEmpty) labels.add(label);
    node.visitChildren((dynamic child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode,
  );
  return labels;
}

void main() {
  testWidgets('L-07 field keeps focus/state when error clears', (tester) async {
    final controller = TextEditingController();
    String? error = 'خطا';
    late StateSetter setOuter;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) {
            setOuter = setState;
            return SadafField(
              label: 'عنوان',
              controller: controller,
              error: error,
              onChanged: (v) {
                if (error != null) setState(() => error = null);
              },
            );
          },
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
    final stateBefore = tester.state(find.byType(TextField));
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField), 'سلام');
    await tester.pump();
    expect(error, isNull);
    expect(
      identical(stateBefore, tester.state(find.byType(TextField))),
      isTrue,
      reason: 'EditableText state must survive the error clearing',
    );
    expect(FocusManager.instance.primaryFocus?.hasFocus, isTrue);
    expect(controller.text, 'سلام');
    // And a fresh error does not rebuild it either.
    setOuter(() => error = 'دوباره');
    await tester.pump();
    expect(
      identical(stateBefore, tester.state(find.byType(TextField))),
      isTrue,
    );
    expect(find.byType(SadafShake), findsOneWidget);
  });

  testWidgets('L-11 reduced-motion route is opaque at once', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Column(
                children: [
                  const Text('UNDER'),
                  SadafButton(
                    label: 'برو',
                    onTap: () => Navigator.of(context).push(
                      SadafPageRoute<void>(
                        builder: (_) => const Scaffold(body: Text('OVER')),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('برو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('OVER'), findsOneWidget);
    // The incoming page carries its opaque ambient backdrop even
    // under reduced motion, so UNDER cannot ghost through.
    expect(find.byKey(const ValueKey('sadaf-route-backdrop')), findsWidgets);
    final transforms = tester.widgetList<Transform>(find.byType(Transform));
    expect(
      transforms.every((t) => t.transform.getTranslation().x == 0),
      isTrue,
      reason: 'no slide offset under reduced motion',
    );
    await tester.pumpAndSettle();
  });

  testWidgets('L-12 incoming tab is visible immediately', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: LocketShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Tap the second tab (accounts) by its label.
    final labels = find.byType(SadafTabBar);
    expect(labels, findsOneWidget);
    await tester.tap(
      find.descendant(of: labels, matching: find.byType(InkWell)).at(1),
    );
    await tester.pump(const Duration(milliseconds: 50));
    final opacities = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .map((o) => o.opacity)
        .toList();
    // The selected tab targets opacity 1 with no interval delay:
    // its AnimatedOpacity curve starts at 0, not at 0.5.
    final incoming = tester
        .widgetList<AnimatedOpacity>(find.byType(AnimatedOpacity))
        .firstWhere((o) => o.opacity == 1);
    expect(incoming.curve.transform(0.1), greaterThan(0));
    expect(opacities, contains(1));
    await tester.pumpAndSettle();
  });

  testWidgets('L-13 tap target and bank card work by keyboard', (tester) async {
    var taps = 0;
    var cardTaps = 0;
    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            SadafTapTarget(
              semanticLabel: 'هدف',
              onTap: () => taps++,
              child: const SizedBox(width: 100, height: 48, child: Text('هدف')),
            ),
            SadafBankCard(
              bankName: 'بانک تست',
              figure: '۱۰۰',
              maskedTail: '•••• ۱۲۳۴',
              gradient: SadafColor.bankGradients.first,
              onTap: () => cardTaps++,
            ),
          ],
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(cardTaps, 1);
  });

  testWidgets('L-13 chip long-press has a keyboard equivalent (F2)', (
    tester,
  ) async {
    var longPresses = 0;
    await tester.pumpWidget(
      _wrap(
        SadafChip(
          label: 'دسته',
          selected: false,
          onTap: () {},
          onLongPress: () => longPresses++,
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.f2);
    await tester.pump();
    expect(longPresses, 1);
  });

  testWidgets('L-14 labels are read once', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            SadafChip(label: 'همه', selected: true, onTap: () {}),
            SadafButton(label: 'ذخیره', onTap: () {}),
            SadafRow(title: 'تنظیمات', caption: 'شرح', onTap: () {}),
            SadafBanner(text: 'پیام مهم', onTap: () {}),
            SadafSwitch(value: true, label: 'کلید', onChanged: (_) {}),
            const SadafTotp(code: '123456', secondsLeft: 20),
          ],
        ),
      ),
    );
    await tester.pump();
    final labels = _semanticsLabels(tester);
    for (final label in ['همه', 'ذخیره', 'کلید']) {
      expect(
        labels.where((l) => l == label).length,
        1,
        reason: '$label must appear exactly once: $labels',
      );
    }
    expect(labels.any((l) => l.contains('همه\nهمه')), isFalse);
    expect(labels.any((l) => l.contains('ذخیره\nذخیره')), isFalse);
    expect(
      labels.where((l) => l.contains('تنظیمات')).length,
      1,
      reason: 'row title once: $labels',
    );
    expect(labels.where((l) => l.contains('پیام مهم')).length, 1);
    // TOTP code itself stays readable.
    expect(labels.any((l) => l.contains('۱ ۲ ۳ ۴ ۵ ۶')), isTrue);
    handle.dispose();
  });

  testWidgets('L-15 dirty guard asks before discarding', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: SadafButton(
                label: 'ویرایش',
                onTap: () => Navigator.of(context).push(
                  SadafPageRoute<void>(
                    builder: (_) => const SadafDirtyGuard(
                      dirty: true,
                      child: Scaffold(body: Text('فرم')),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ویرایش'));
    await tester.pumpAndSettle();
    expect(find.text('فرم'), findsOneWidget);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    await navigator.maybePop();
    await tester.pumpAndSettle();
    // Guard intercepted: sheet up, form still underneath.
    expect(find.text('فرم'), findsOneWidget);
    expect(find.text('دور ریختن تغییرات؟'), findsWidgets);
    // Stay: form still there.
    await tester.tap(find.text('ماندن و ادامه ویرایش'));
    await tester.pumpAndSettle();
    expect(find.text('فرم'), findsOneWidget);
    // Discard: back to home.
    await navigator.maybePop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('دور ریختن تغییرات'));
    await tester.pumpAndSettle();
    expect(find.text('فرم'), findsNothing);
    expect(find.text('ویرایش'), findsOneWidget);
  });

  test('L-15 note flush registry runs registered flushers', () async {
    var flushed = 0;
    Future<void> flusher() async => flushed++;
    NoteFlushRegistry.register(flusher);
    await NoteFlushRegistry.flushAll();
    NoteFlushRegistry.unregister(flusher);
    await NoteFlushRegistry.flushAll();
    expect(flushed, 1);
  });

  test('L-25 token contrast on worst ambient halo', () {
    double ratio(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    // Halo peaks composited over bg (tokens.dart painter alphas).
    final halos = [
      Color.alphaBlend(SadafColor.amb1.withValues(alpha: 0.55), SadafColor.bg),
      Color.alphaBlend(SadafColor.amb2.withValues(alpha: 0.50), SadafColor.bg),
      Color.alphaBlend(SadafColor.amb3.withValues(alpha: 0.45), SadafColor.bg),
      Color.alphaBlend(SadafColor.amb4.withValues(alpha: 0.40), SadafColor.bg),
    ];
    for (final halo in halos) {
      expect(ratio(SadafColor.pos, halo), greaterThanOrEqualTo(4.5));
      expect(ratio(SadafColor.ink3, halo), greaterThanOrEqualTo(4.5));
      expect(
        ratio(Color.alphaBlend(SadafColor.fieldLine, halo), halo),
        greaterThanOrEqualTo(3),
      );
    }
    expect(
      ratio(
        Color.alphaBlend(SadafColor.fieldLine, SadafColor.white),
        SadafColor.white,
      ),
      greaterThanOrEqualTo(3),
    );
  });

  testWidgets('L-30 error state retries', (tester) async {
    var retries = 0;
    await tester.pumpWidget(_wrap(SadafErrorState(onRetry: () => retries++)));
    await tester.tap(find.text('دوباره تلاش کنید'));
    expect(retries, 1);
  });
}
