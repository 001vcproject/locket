// Stage 1 token board capture (R-092). Inert unless env set.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage1 token board', (tester) async {
    if (dir == null || dir.isEmpty) return;
    await tester.runAsync(() async {
      final loader = FontLoader('Vazirmatn');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        final b = await File('assets/fonts/Vazirmatn-$w.ttf').readAsBytes();
        loader.addFont(Future.value(ByteData.view(b.buffer)));
      }
      await loader.load();
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Widget swatch(String name, Color c) => Container(
      width: 104,
      height: 64,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(SadafRadius.md),
        border: Border.all(color: SadafColor.edge),
      ),
      alignment: Alignment.center,
      child: Text(
        name,
        style: SadafType.style(
          SadafType.cap,
          FontWeight.w600,
          // Label colour follows swatch luminance: dark swatches
          // (accent/ink/pos/neg) get the on-colour, light ones ink.
          // Ink on ink was invisible (owner catch, 2026-12-26).
          color: c.computeLuminance() < 0.18 ? SadafColor.on : SadafColor.ink,
        ),
      ),
    );
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: RepaintBoundary(
          key: key,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: SadafAmbient(
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(SadafSpace.s4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'توکن‌های صدف — مرحله ۱',
                        style: SadafType.style(
                          SadafType.h,
                          FontWeight.w800,
                          color: SadafColor.ink,
                        ),
                      ),
                      const SizedBox(height: SadafSpace.s4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          swatch('پس‌زمینه', SadafColor.bg),
                          swatch('آبی اصلی', SadafColor.accent),
                          swatch('متن', SadafColor.ink),
                          swatch('مثبت', SadafColor.pos),
                          swatch('منفی', SadafColor.neg),
                          swatch('هشدار', SadafColor.warnSoft),
                          swatch('هلویی', SadafColor.amb1),
                          swatch('آبی هاله', SadafColor.amb2),
                          swatch('نعنایی', SadafColor.amb3),
                        ],
                      ),
                      const SizedBox(height: SadafSpace.s5),
                      Text(
                        'موجودی کل',
                        style: SadafType.style(
                          SadafType.sm,
                          FontWeight.w500,
                          color: SadafColor.ink2,
                        ),
                      ),
                      Text(
                        '۱۲٬۳۴۵٬۰۰۰ تومان',
                        style: SadafType.style(
                          SadafType.hero,
                          FontWeight.w800,
                          color: SadafColor.ink,
                          height: SadafType.lhTight,
                        ),
                      ),
                      const SizedBox(height: SadafSpace.s4),
                      Row(
                        children: [
                          for (final g in SadafColor.bankGradients)
                            Expanded(
                              child: Container(
                                height: 72,
                                margin: const EdgeInsetsDirectional.only(
                                  end: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    SadafRadius.lg,
                                  ),
                                  gradient: LinearGradient(
                                    colors: g,
                                    begin: Alignment.topRight,
                                    end: Alignment.bottomLeft,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: SadafSpace.s5),
                      Container(
                        height: SadafSize.btn,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: SadafColor.accent,
                          borderRadius: BorderRadius.circular(SadafRadius.pill),
                        ),
                        child: Text(
                          'دکمه اصلی',
                          style: SadafType.style(
                            SadafType.body,
                            FontWeight.w700,
                            color: SadafColor.on,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(dir).create(recursive: true);
      await File('$dir/stage1-token-board.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    });
  });
}
