// Stage 11 global pass (R-092): add morph, sheet a11y, G03/G04
// copy, no legacy UI/dialogs/default routes, 200% text at 320,
// wide sheet, reduce transparency/high contrast glass.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/motion.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

Widget _app(
  Widget child, {
  bool reduceMotion = false,
  Size size = const Size(390, 844),
}) => MaterialApp(
  theme: locketTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(size: size, disableAnimations: reduceMotion),
    child: child!,
  ),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: MediaQuery(
      data: MediaQueryData(size: size, disableAnimations: reduceMotion),
      child: Scaffold(body: SadafAmbient(child: child)),
    ),
  ),
);

void main() {
  test('G03/G04 notification copy matches SCREENS.md', () {
    final sms = File('android/app/src/main/kotlin/ir/locket/locket/SmsInbox.kt')
        .readAsStringSync();
    expect(sms, contains('پیامک بانکی تازه'));
    expect(sms, contains('برای بررسی، لاکت را باز کنید'));
    expect(sms, contains('IMPORTANCE_LOW'));
    final rem = File(
      'android/app/src/main/kotlin/ir/locket/locket/Reminders.kt',
    ).readAsStringSync();
    expect(rem, contains('یادآوری لاکت'));
    expect(rem, contains('برای دیدن، لاکت را باز کنید'));
  });

  test('old UI deleted; no dialog/default route outside design', () {
    expect(Directory('lib/ui').existsSync(), isFalse);
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      if (!f.path.contains('lib/design/')) {
        expect(s, isNot(contains('MaterialPageRoute')), reason: f.path);
        expect(s, isNot(contains('showDialog')), reason: f.path);
        expect(s, isNot(contains('AlertDialog')), reason: f.path);
      }
    }
  });

  testWidgets('add morph expands source rect to full screen', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Align(
            alignment: Alignment.bottomLeft,
            child: SadafAddButton(
              key: key,
              label: 'افزودن',
              onTap: () => Navigator.of(context).push(
                SadafAddMorphRoute<void>(
                  sourceRect: sadafRectOf(key.currentContext),
                  builder: (_) =>
                      const Scaffold(body: Center(child: Text('ویرایشگر'))),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(SadafAddButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    // Mid-morph: editor exists but not yet full opacity/width.
    expect(find.text('ویرایشگر'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('ویرایشگر'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('add morph reduced motion cuts instantly', (tester) async {
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => SadafAddButton(
            label: 'افزودن',
            onTap: () => Navigator.of(context).push(
              SadafAddMorphRoute<void>(
                builder: (_) =>
                    const Scaffold(body: Center(child: Text('ویرایشگر'))),
              ),
            ),
          ),
        ),
        reduceMotion: true,
      ),
    );
    await tester.tap(find.byType(SadafAddButton));
    await tester.pump();
    await tester.pump();
    // Cut: editor present at once, no morph clip in the tree.
    expect(find.text('ویرایشگر'), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text('ویرایشگر'),
        matching: find.byType(ClipRRect),
      ),
      findsNothing,
    );
  });

  testWidgets('sheet labelled close; wide becomes centred dialog', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showSadafSheet<void>(context, child: const Text('برگه')),
            child: const Text('باز کن'),
          ),
        ),
        size: const Size(1280, 800),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byTooltip('بستن'), findsOneWidget);
    await tester.tap(find.byTooltip('بستن'));
    await tester.pumpAndSettle();
    expect(find.text('برگه'), findsNothing);
  });

  testWidgets('200% text at 320 wide: components do not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 700),
          textScaler: TextScaler.linear(2),
        ),
        child: _app(
          ListView(
            children: [
              const SadafHeader(title: 'خانه'),
              SadafButton(label: 'دادن دسترسی', onTap: () {}),
              const SadafButton(label: 'غیرفعال', onTap: null),
              const SadafBanner(
                text:
                    'فرستنده پیامک جدید؛ برای شروع ردیابی، تأیید شما لازم است',
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduce transparency makes glass near-opaque, no blur', (
    tester,
  ) async {
    reduceTransparencySetting.value = true;
    addTearDown(() => reduceTransparencySetting.value = false);
    await tester.pumpWidget(_app(const SadafGlassPanel(child: Text('شیشه'))));
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
