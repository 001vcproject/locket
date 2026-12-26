// Stage 11 capture (R-092): add-morph frames, 200% text, 320,
// wide sheet dialog, Jalali picker. Inert unless
// LOCKET_CAPTURE_DIR set. Real Vazirmatn; synthetic data only.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/jalali_picker_sheet.dart';
import 'package:locket/design/motion.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/design/tokens.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage11 captures', (tester) async {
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
        final image = await boundary.toImage(pixelRatio: 1);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('$dir/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      });
    }

    var seq = 0;
    Widget app(Widget child, {double textScale = 1}) => RepaintBoundary(
      child: MaterialApp(
        key: ValueKey(seq++),
        debugShowCheckedModeBanner: false,
        theme: locketTheme(),
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, c) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: c!,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SadafAmbient(child: child),
        ),
      ),
    );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Add morph frames.
    final key = GlobalKey();
    await tester.pumpWidget(
      app(
        Scaffold(
          backgroundColor: Colors.transparent,
          body: Stack(
            children: [
              const Padding(
                padding: EdgeInsets.all(20),
                child: SadafHeader(title: 'دفترچه'),
              ),
              Positioned(
                left: 20,
                bottom: 100,
                child: Builder(
                  builder: (context) => SadafAddButton(
                    key: key,
                    label: 'یادداشت جدید',
                    onTap: () => Navigator.of(context).push(
                      SadafAddMorphRoute<void>(
                        sourceRect: sadafRectOf(key.currentContext),
                        builder: (_) => Scaffold(
                          backgroundColor: Colors.transparent,
                          body: SadafAmbient(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SadafHeader(title: 'یادداشت جدید'),
                                  const SizedBox(height: 16),
                                  SadafField(
                                    label: 'عنوان',
                                    controller: TextEditingController(),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await shot('add-morph-0');
    await tester.tap(find.byType(SadafAddButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    await shot('add-morph-1');
    await tester.pump(const Duration(milliseconds: 160));
    await shot('add-morph-2');
    await tester.pumpAndSettle();
    await shot('add-morph-3');

    // 200% text + 320 width.
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpWidget(
      app(
        Scaffold(
          backgroundColor: Colors.transparent,
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const SadafHeader(title: 'خانه'),
              const SizedBox(height: 12),
              SadafButton(label: 'دادن دسترسی', onTap: () {}),
              const SizedBox(height: 12),
              const SadafButton(label: 'غیرفعال', onTap: null),
              const SizedBox(height: 12),
              const SadafBanner(
                text:
                    'فرستنده پیامک جدید؛ برای شروع ردیابی، تأیید شما لازم است',
              ),
            ],
          ),
        ),
        textScale: 2,
      ),
    );
    await tester.pump();
    await shot('text200-320');

    // Jalali picker (weekday columns شنبه..جمعه).
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpWidget(
      app(
        Scaffold(
          backgroundColor: Colors.transparent,
          body: Builder(
            builder: (context) => Center(
              child: SadafButton(
                label: 'انتخاب تاریخ',
                onTap: () => showJalaliPickerSheet(
                  context,
                  initial: const JalaliDate(1405, 10, 7),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('انتخاب تاریخ'));
    await tester.pumpAndSettle();
    await shot('jalali-picker');

    // Wide sheet dialog.
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpWidget(
      app(
        Scaffold(
          backgroundColor: Colors.transparent,
          body: Builder(
            builder: (context) => Center(
              child: SadafButton(
                label: 'باز کن',
                onTap: () => showSadafSheet<void>(
                  context,
                  semanticLabel: 'برگه',
                  child: const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('برگه در پنجره پهن، وسط و با سقف ۵۶۰'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pumpAndSettle();
    await shot('wide-sheet');
  });
}
