// R-094 part 3 capture: push/pop frame sequence between a
// Home-like shell page (real Sadaf tab bar) and the real SMS
// senders page, 390x844 with the real Vazirmatn font, proving
// no ghosting/overlap and no tab bar over the incoming page.
// Inert unless LOCKET_CAPTURE_DIR is set.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/motion.dart';
import 'package:locket/design/nav.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/design/tokens.dart';
import 'package:locket/features/accounting/senders_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('R-094 transition frame sequence', (tester) async {
    if (dir == null || dir.isEmpty) return;
    hideAmountsSetting.value = false;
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

    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final now = DateTime.now().toUtc();
    Future<void> sender(String id, String bank, String status) => db
        .into(db.smsSenders)
        .insert(
          SmsSendersCompanion.insert(
            id: 'sender:$id',
            createdAt: now,
            updatedAt: now,
            senderId: id,
            bank: bank,
            status: status,
            firstSeenAt: now,
            lastSeenAt: now,
          ),
        );
    await sender('MELLAT', 'mellat', 'pending');
    await sender('BLU', 'blu', 'approved');
    await sender('TEJARAT', 'tejarat', 'rejected');
    await db
        .into(db.smsInboxItems)
        .insert(
          SmsInboxItemsCompanion.insert(
            id: 'inbox-blu-1',
            createdAt: now,
            updatedAt: now,
            sender: 'BLU',
            kind: 'transaction',
            fingerprint: 'inbox-blu-1',
            receivedAt: now,
            bank: 'blu',
            direction: const Value('credit'),
            amountRial: const Value(25000000),
            balanceRial: const Value(284500000),
            accountTail: const Value('0001'),
            status: 'recorded',
          ),
        );

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final items = [
      for (final m in sadafBarModules())
        SadafTabItem(m.icon, m.selectedIcon, m.title),
    ];
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: locketTheme().copyWith(
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {
                TargetPlatform.android: SadafPageTransitions(),
                TargetPlatform.windows: SadafPageTransitions(),
                TargetPlatform.iOS: SadafPageTransitions(),
                TargetPlatform.macOS: SadafPageTransitions(),
                TargetPlatform.linux: SadafPageTransitions(),
                TargetPlatform.fuchsia: SadafPageTransitions(),
              },
            ),
          ),
          locale: const Locale('fa', 'IR'),
          builder: (context, child) => SadafAmbient(child: child!),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                backgroundColor: Colors.transparent,
                body: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'خانه',
                          style: SadafType.style(
                            SadafType.h,
                            FontWeight.w800,
                            color: SadafColor.ink,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'موجودی کل: ۵۰٬۱۱۵٬۰۰۰ تومان',
                          style: SadafType.style(
                            SadafType.body,
                            FontWeight.w600,
                            color: SadafColor.ink2,
                          ),
                        ),
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: () => Navigator.of(context).push(
                            SadafPageRoute<void>(
                              builder: (_) => Directionality(
                                textDirection: TextDirection.rtl,
                                child: SmsSendersPage(database: db),
                              ),
                            ),
                          ),
                          child: const Text('فرستنده‌های پیامک'),
                        ),
                      ],
                    ),
                  ),
                ),
                bottomNavigationBar: SadafTabBar(
                  items: items,
                  selectedIndex: 0,
                  onSelected: (_) {},
                  badges: const [0, 1, 0, 0, 0],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('push-0-home');

    // Push frames every 60ms of the 300ms slide.
    await tester.tap(find.text('فرستنده‌های پیامک'));
    await tester.pump();
    for (var i = 1; i <= 4; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await shot('push-$i-${i * 60}ms');
    }
    await tester.pumpAndSettle();
    await shot('push-5-senders-settled');
    expect(find.text('فرستنده‌های پیامک'), findsWidgets);

    // Pop frames: tap the page back affordance if present, else
    // pop through the navigator.
    final back = find.byIcon(Icons.arrow_back);
    if (back.evaluate().isNotEmpty) {
      await tester.tap(back.first);
    } else {
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
    }
    await tester.pump();
    for (var i = 1; i <= 4; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await shot('pop-$i-${i * 60}ms');
    }
    await tester.pumpAndSettle();
    await shot('pop-5-home-settled');
    expect(tester.takeException(), isNull);
  });
}
