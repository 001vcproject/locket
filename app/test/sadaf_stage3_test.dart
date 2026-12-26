// Stage 3 (R-092): navigation registries, motion core, liquid
// lens. Values are MOTION.md / EXTENDING.md verbatim.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/motion.dart';
import 'package:locket/design/nav.dart';
import 'package:locket/design/surfaces.dart';
import 'package:material_ui/material_ui.dart';

const _items = [
  SadafTabItem(Icons.home_outlined, Icons.home, 'خانه'),
  SadafTabItem(
    Icons.account_balance_wallet_outlined,
    Icons.account_balance_wallet,
    'حساب‌ها',
  ),
  SadafTabItem(Icons.note_alt_outlined, Icons.note_alt, 'دفترچه'),
  SadafTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
  SadafTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
];

Widget _bar({
  required int selected,
  required ValueChanged<int> onSelected,
  bool reduce = false,
  List<int> badges = const [],
}) => MaterialApp(
  theme: locketTheme(),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: const SizedBox.expand(),
        bottomNavigationBar: SadafTabBar(
          items: _items,
          selectedIndex: selected,
          onSelected: onSelected,
          badges: badges,
        ),
      ),
    ),
  ),
);

void main() {
  group('motion core (MOTION.md)', () {
    test('nine springs carry the exact table values', () {
      expect(SadafSpring.all.length, 9);
      expect(SadafSpring.lens.stiffness, 380);
      expect(SadafSpring.lens.damping, 30);
      expect(SadafSpring.card.stiffness, 260);
      expect(SadafSpring.hinge.mass, 1.1);
      expect(SadafSpring.press.stiffness, 600);
    });

    test('gesture thresholds match the spec', () {
      expect(SadafGesture.slop, 8);
      expect(SadafGesture.sheetDismissPx, 120);
      expect(SadafGesture.sheetDismissVelocity, 700);
      expect(SadafGesture.deckPx, 96);
      expect(SadafGesture.rowSwipePx, 96);
      expect(SadafGesture.pullRefreshPx, 72);
      expect(SadafGesture.cardFanPxPerPercent, 1.6);
    });

    testWidgets('spring value settles on target; reduce jumps', (tester) async {
      late SadafSpringValue value;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              value = SadafSpringValue(
                vsync: tester,
                initial: 0,
                spring: SadafSpring.lens,
              );
              return const SizedBox();
            },
          ),
        ),
      );
      value.animateTo(100);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(value.value, greaterThan(0));
      expect(value.value, lessThan(130)); // slight overshoot only
      await tester.pumpAndSettle();
      expect(value.value, closeTo(100, 0.1));
      // Interruption: stop keeps the current value.
      value.animateTo(0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      value.stop();
      final frozen = value.value;
      await tester.pump(const Duration(milliseconds: 200));
      expect(value.value, frozen);
      // Reduced: instant.
      value.reduceMotion = true;
      value.animateTo(42);
      expect(value.value, 42);
      value.dispose();
    });
  });

  group('registries (EXTENDING.md)', () {
    test('bar is Home + three pinned + More, never over five', () {
      final bar = sadafBarModules();
      expect(bar.map((m) => m.id), [
        'home',
        'accounts',
        'notebook',
        'vault',
        'more',
      ]);
      final many = [
        for (var i = 0; i < 8; i++)
          SadafModule(
            id: 'm$i',
            title: 'بخش $i',
            icon: Icons.circle_outlined,
            selectedIcon: Icons.circle,
            pinned: i < 6,
          ),
      ];
      expect(sadafBarModules(many).length, 5);
      expect(sadafOverflowModules(many).length, 5);
      expect(sadafModuleListNeedsSearch(many), isFalse);
      expect(
        sadafModuleListNeedsSearch([
          for (var i = 0; i < 12; i++)
            SadafModule(
              id: 'm$i',
              title: 'بخش',
              icon: Icons.circle_outlined,
              selectedIcon: Icons.circle,
            ),
        ]),
        isTrue,
      );
    });

    test('home cards over six sit behind more; filters overflow', () {
      final cards = [
        for (var i = 0; i < 8; i++)
          SadafHomeCard(id: 'c$i', build: (_) => const SizedBox()),
      ];
      final split = sadafHomeCards(cards);
      expect(split.visible.length, 6);
      expect(split.behindMore.length, 2);
      expect(sadafFilterOverflow(6).allFiltersSheet, isFalse);
      expect(sadafFilterOverflow(7).visibleChips, 5);
      expect(sadafFilterOverflow(7).allFiltersSheet, isTrue);
    });
  });

  group('liquid lens tab bar', () {
    testWidgets('tap selects; badge announced in Persian', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selected = 0;
      await tester.pumpWidget(
        _bar(
          selected: selected,
          badges: const [0, 3, 0, 0, 0],
          onSelected: (i) => selected = i,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp('۳ مورد نیازمند توجه')),
        findsOneWidget,
      );
      await tester.tap(find.text('دفترچه'));
      expect(selected, 2);
    });

    testWidgets('drag on the bar snaps to nearest tab', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selected = 0;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _bar(
            selected: selected,
            onSelected: (i) => setState(() => selected = i),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Drag left from Home (right edge in RTL) across two tabs.
      final bar = tester.getRect(find.byType(SadafTabBar));
      final start = Offset(bar.right - 50, bar.center.dy);
      await tester.dragFrom(start, const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduce motion: lens jumps, no animation pending', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var selected = 0;
      await tester.pumpWidget(
        StatefulBuilder(
          builder: (context, setState) => _bar(
            selected: selected,
            reduce: true,
            onSelected: (i) => setState(() => selected = i),
          ),
        ),
      );
      await tester.tap(find.text('گاوصندوق'));
      await tester.pump();
      expect(selected, 3);
      // The lens is already at the vault tab after one frame:
      // it jumped instead of springing across.
      final bar = tester.getRect(find.byType(SadafTabBar));
      final lensFinder = find.descendant(
        of: find.byType(SadafTabBar),
        matching: find.byWidgetPredicate(
          (w) => w is DecoratedBox && w.decoration is BoxDecoration,
        ),
      );
      final lens = [
        for (final e in lensFinder.evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ].firstWhere((r) => r.height == 56);
      final slot = (bar.width - 28) / 5;
      final vaultCentre = bar.left + 14 + slot * 1.5;
      expect(lens.center.dx, closeTo(vaultCentre, 1));
      expect(lens.width, closeTo(56, 1));
    });
  });
}
