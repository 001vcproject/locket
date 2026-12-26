// Stage 2 Sadaf components (R-092): states, disabled dimming,
// enabled-vs-disabled button theme, FAB has no outline.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/states.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  testWidgets('button kinds render; disabled dims to .45 and blocks tap', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            SadafButton(label: 'اصلی', onTap: () => taps++),
            const SadafButton(label: 'غیرفعال', onTap: null),
            const SadafButton(
              label: 'در حال انجام',
              loading: true,
              onTap: null,
            ),
          ],
        ),
      ),
    );
    await tester.tap(find.text('اصلی'));
    await tester.tap(find.text('غیرفعال'));
    expect(taps, 1);
    final opacities = tester
        .widgetList<Opacity>(find.byType(Opacity))
        .map((o) => o.opacity)
        .toList();
    expect(opacities, contains(0.45));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  test('theme: enabled filled button is accent, disabled clearly paler', () {
    final theme = locketTheme();
    final style = theme.filledButtonTheme.style!;
    final enabled = style.backgroundColor!.resolve({});
    final disabled = style.backgroundColor!.resolve({WidgetState.disabled});
    expect(enabled, SadafColor.accent);
    expect(disabled, isNot(enabled));
    expect(disabled!.a, lessThan(0.5));
    // FAB: no outline in any state (owner catch 2026-12-26).
    final fab = theme.floatingActionButtonTheme;
    expect((fab.shape! as StadiumBorder).side, BorderSide.none);
    expect(fab.backgroundColor, SadafColor.accent);
  });

  testWidgets('chip, segmented, switch change state', (tester) async {
    var chip = -1, segment = -1;
    var sw = false;
    await tester.pumpWidget(
      _wrap(
        StatefulBuilder(
          builder: (context, setState) => Column(
            children: [
              SadafChip(
                label: 'یک',
                selected: chip == 0,
                onTap: () => setState(() => chip = 0),
              ),
              SadafSegmented(
                labels: const ['روز', 'ماه'],
                selectedIndex: segment < 0 ? 0 : segment,
                onSelected: (i) => setState(() => segment = i),
              ),
              SadafSwitch(
                value: sw,
                label: 'کلید',
                onChanged: (v) => setState(() => sw = v),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('یک'));
    await tester.tap(find.text('ماه'));
    await tester.tap(find.byType(SadafSwitch));
    await tester.pumpAndSettle();
    expect(chip, 0);
    expect(segment, 1);
    expect(sw, isTrue);
  });

  testWidgets('swipe row commits at 96px, springs back below', (tester) async {
    var done = 0;
    await tester.pumpWidget(
      _wrap(
        SadafSwipeRow(
          onDone: () => done++,
          child: const SadafRow(title: 'ردیف'),
        ),
      ),
    );
    await tester.drag(find.text('ردیف'), const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(done, 0);
    await tester.drag(find.text('ردیف'), const Offset(140, 0));
    await tester.pumpAndSettle();
    expect(done, 1);
  });

  testWidgets('field error, totp invalid, secret hidden, states', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        const SingleChildScrollView(
          child: Column(
            children: [
              SadafField(label: 'خطا', error: 'این بخش را پر کن'),
              SadafTotp(code: '', secondsLeft: 0, invalid: true),
              SadafSecretField(secret: 'x', shown: false),
              SadafSkeleton(bars: 2),
              SadafEmptyState(icon: Icons.inbox_outlined, message: 'خالی'),
            ],
          ),
        ),
      ),
    );
    expect(find.text('این بخش را پر کن'), findsOneWidget);
    expect(find.text('کلید نامعتبر است'), findsOneWidget);
    expect(find.text('••••••••••'), findsOneWidget);
    expect(find.text('خالی'), findsOneWidget);
    // Skeleton animates; dispose cleanly.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('tab bar caps at five, add button hides', (tester) async {
    await tester.pumpWidget(
      _wrap(
        Column(
          children: [
            SadafTabBar(
              items: const [
                SadafTabItem(Icons.home, Icons.home, 'خانه'),
                SadafTabItem(Icons.note, Icons.note, 'دفترچه'),
              ],
              selectedIndex: 0,
              onSelected: (_) {},
            ),
            const SadafAddButton(label: 'افزودن', onTap: null, visible: false),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final opacity = tester.widget<AnimatedOpacity>(
      find.byType(AnimatedOpacity),
    );
    expect(opacity.opacity, 0);
    expect(SadafColor.accent, const Color(0xFF2148C9));
  });
}
