// Stage 2 capture (R-092): gallery in all states + FAB/button
// checks. Inert unless LOCKET_CAPTURE_DIR is set.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader, LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/tokens.dart';
import 'package:locket/features/gallery.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage2 captures', (tester) async {
    if (dir == null || dir.isEmpty) return;
    await tester.runAsync(() async {
      final loader = FontLoader('Vazirmatn');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final b = await File('assets/fonts/Vazirmatn-$w.ttf').readAsBytes();
        loader.addFont(Future.value(ByteData.view(b.buffer)));
      }
      await loader.load();
      // Material icons font for real glyphs.
      final icons = FontLoader('MaterialIcons');
      final ib = await File(
        '${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
      ).readAsBytes();
      icons.addFont(Future.value(ByteData.view(ib.buffer)));
      await icons.load();
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => Directory(dir).create(recursive: true));

    Future<void> shot(GlobalKey key, String name) async {
      await tester.pump(const Duration(milliseconds: 400));
      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 2);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    // Gallery, scrolled through every section.
    final gKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: locketTheme(),
        home: RepaintBoundary(
          key: gKey,
          child: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: ComponentGalleryPage(),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    final scrollable = find.byType(Scrollable).first;
    for (var i = 0; i < 7; i++) {
      await shot(gKey, 'gallery-$i');
      await tester.drag(scrollable, const Offset(0, -760));
      await tester.pump(const Duration(milliseconds: 500));
    }

    // FAB + plain buttons: unfocused, then FAB keyboard-focused.
    final fKey = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: locketTheme(),
        home: RepaintBoundary(
          key: fKey,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SadafAmbient(
              child: Scaffold(
                backgroundColor: Colors.transparent,
                body: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 40),
                      Text(
                        'بررسی دکمه‌ها',
                        style: SadafType.style(
                          SadafType.h,
                          FontWeight.w800,
                          color: SadafColor.ink,
                        ),
                      ),
                      const SizedBox(height: 24),
                      FilledButton.icon(
                        onPressed: () {},
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('ساختن فایل پشتیبان'),
                      ),
                      const SizedBox(height: 12),
                      const FilledButton(
                        onPressed: null,
                        child: Text('غیرفعال'),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () {},
                        icon: const Icon(Icons.upload_outlined),
                        label: const Text('بازیابی از فایل پشتیبان'),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () {},
                        child: const Text('دادن دسترسی'),
                      ),
                    ],
                  ),
                ),
                floatingActionButton: FloatingActionButton.extended(
                  onPressed: () {},
                  icon: const Icon(Icons.add),
                  label: const Text('یادداشت جدید'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await shot(fKey, 'fab-buttons-unfocused');
    // Move keyboard focus onto the FAB.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump(const Duration(milliseconds: 300));
    await shot(fKey, 'fab-buttons-focused');
  });
}
