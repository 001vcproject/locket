// Stage 3 capture (R-092): shell capsule bar + liquid lens
// frames, Windows rail, double-back toast. Inert unless
// LOCKET_CAPTURE_DIR is set.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage3 captures', (tester) async {
    if (dir == null || dir.isEmpty) return;
    await tester.runAsync(() async {
      final loader = FontLoader('Vazirmatn');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final b = await File('assets/fonts/Vazirmatn-$w.ttf').readAsBytes();
        loader.addFont(Future.value(ByteData.view(b.buffer)));
      }
      await loader.load();
      final icons = FontLoader('MaterialIcons');
      final ib = await File(
        '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes();
      icons.addFont(Future.value(ByteData.view(ib.buffer)));
      await icons.load();
      await Directory(dir).create(recursive: true);
    });

    Future<void> shot(String name) async {
      await tester.runAsync(() async {
        final boundary = tester.renderObject(
          find.byType(RepaintBoundary).first,
        ) as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    // Phone shell through the real unlock flow, seeded accounts.
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(child: await testLockApp(seedAccounts: true)),
    );
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await shot('shell-home');

    // Liquid lens frames: tap Accounts, capture mid-flight.
    await tester.tap(find.text('حساب‌ها').last);
    await tester.pump();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await shot('lens-frame-$i');
    }
    await tester.pumpAndSettle();
    await shot('shell-accounts');

    // Back from a tab root returns Home; back on Home shows the
    // double-back toast (072-H01).
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await shot('shell-back-home');
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('برای خروج دوباره برگشت را بزنید'), findsOneWidget);
    await tester.pump();
    await shot('shell-double-back-toast');
    await tester.pumpAndSettle(const Duration(seconds: 4));

    // Windows rail at desktop size.
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    await shot('windows-rail');
    expect(find.byType(SadafSideRail), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Lens drag still, isolated on the ambient background.
    tester.view.physicalSize = const Size(390, 844);
    var selected = 0;
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: SadafAmbient(
              child: StatefulBuilder(
                builder: (context, setState) => Scaffold(
                  backgroundColor: Colors.transparent,
                  body: Center(
                    child: Text(
                      'نوار پایین و لنز مایع',
                      style: SadafType.style(
                        SadafType.h,
                        FontWeight.w800,
                        color: SadafColor.ink,
                      ),
                    ),
                  ),
                  bottomNavigationBar: SadafTabBar(
                    items: const [
                      SadafTabItem(Icons.home_outlined, Icons.home, 'خانه'),
                      SadafTabItem(
                        Icons.account_balance_wallet_outlined,
                        Icons.account_balance_wallet,
                        'حساب‌ها',
                      ),
                      SadafTabItem(
                        Icons.note_alt_outlined,
                        Icons.note_alt,
                        'دفترچه',
                      ),
                      SadafTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
                      SadafTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
                    ],
                    selectedIndex: selected,
                    badges: const [0, 3, 2, 0, 0],
                    onSelected: (i) => setState(() => selected = i),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('tabbar-badges');
  });
}
