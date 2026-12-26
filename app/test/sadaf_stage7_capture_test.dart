// Stage 7 capture (R-092): Vault V01-V07 states + frost reveal /
// TOTP / copy motion frames. Inert unless LOCKET_CAPTURE_DIR is
// set. Real Vazirmatn loaded (tofu check mandatory). Seeded
// synthetic data only, never prototype sample data; the TOTP
// code comes from real logic at a fixed clock.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:locket/design/tokens.dart' show SadafAmbient;
import 'package:material_ui/material_ui.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage7 captures', (tester) async {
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

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var appSeq = 0;
    Widget app(Widget child, {bool tabBar = false}) => RepaintBoundary(
      child: MaterialApp(
        key: ValueKey(appSeq++),
        debugShowCheckedModeBanner: false,
        theme: locketTheme(),
        locale: const Locale('fa', 'IR'),
        builder: (context, c) => SadafAmbient(child: c!),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: child,
            bottomNavigationBar: tabBar
                ? SadafTabBar(
                    selectedIndex: 3,
                    badges: const [0, 0, 0, 0, 0],
                    onSelected: (_) {},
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
                      SadafTabItem(Icons.lock_outlined, Icons.lock, 'گاوصندوق'),
                      SadafTabItem(
                        Icons.grid_view_outlined,
                        Icons.grid_view,
                        'بیشتر',
                      ),
                    ],
                  )
                : null,
          ),
        ),
      ),
    );

    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final fixedNow = DateTime.utc(2026, 12, 26, 14, 30, 5);
    late VaultEntry mail;
    late VaultEntry shop;
    await tester.runAsync(() async {
      final vault = VaultService(db);
      mail = await vault.create(
        kind: VaultKind.password,
        title: 'ایمیل کاری',
        username: 'meelad@work.example',
        secret: 'synthetic-fake-secret-71',
        url: 'https://mail.work.example',
        favorite: true,
      );
      await vault.create(
        kind: VaultKind.token,
        title: 'پنل سرور خانه',
        secret: 'synthetic-fake-token-71',
      );
      shop = await vault.create(
        kind: VaultKind.totp,
        title: 'حساب فروشگاه',
        username: 'meelad-shop',
        // RFC 4226 test seed, synthetic only.
        secret: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
        url: 'https://shop.example',
      );
      await vault.create(
        kind: VaultKind.password,
        title: 'مودم خانه',
        username: 'admin-home',
        secret: 'synthetic-fake-modem-71',
      );
    });

    // V01 vault home with TOTP strip.
    await tester.pumpWidget(
      app(VaultPage(database: db, now: () => fixedNow), tabBar: true),
    );
    await tester.pumpAndSettle();
    await shot('v01-home');

    // V02 kind picker.
    await tester.tap(find.bySemanticsLabel('افزودن'));
    await tester.pumpAndSettle();
    await shot('v02-kind-picker');
    await tester.tapAt(const Offset(195, 200));
    await tester.pumpAndSettle();

    // V06 item menu (long press row).
    await tester.longPress(find.text('ایمیل کاری'));
    await tester.pumpAndSettle();
    await shot('v06-menu');
    await tester.tapAt(const Offset(195, 200));
    await tester.pumpAndSettle();

    // V03 detail masked + frost reveal frames + revealed + copy.
    await tester.pumpWidget(
      app(
        VaultDetailPage(
          service: VaultService(db),
          itemId: mail.item.id,
          now: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('v03-masked');
    await tester.tap(find.byTooltip('نمایش'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 120));
      await shot('motion-frost-$i');
    }
    await tester.pumpAndSettle();
    await shot('v03-revealed');
    await tester.tap(find.text('کپی رمز عبور'));
    await tester.pump(const Duration(milliseconds: 300));
    await shot('motion-copy-check');
    await tester.pumpAndSettle();

    // V03 TOTP detail.
    await tester.pumpWidget(
      app(
        VaultDetailPage(
          service: VaultService(db),
          itemId: shop.item.id,
          now: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('v03-totp');

    // V07 trash confirm from detail menu.
    await tester.tap(find.bySemanticsLabel('گزینه‌ها'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('انتقال به سطل'));
    await tester.pumpAndSettle();
    await shot('v07-trash-confirm');
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();

    // V04 editors: password, token, totp + invalid seed error.
    await tester.pumpWidget(
      app(VaultEditorPage(service: VaultService(db), now: () => fixedNow)),
    );
    await tester.pumpAndSettle();
    await shot('v04-password-editor');

    // V05 generator sheet.
    await tester.tap(find.text('ساختن رمز قوی'));
    await tester.pumpAndSettle();
    await shot('v05-generator');
    await tester.tapAt(const Offset(195, 80));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      app(
        VaultEditorPage(
          service: VaultService(db),
          initialKind: VaultKind.token,
          now: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('v04-token-editor');

    await tester.pumpWidget(
      app(
        VaultEditorPage(
          service: VaultService(db),
          initialKind: VaultKind.totp,
          now: () => fixedNow,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('v04-totp-editor');
    await tester.enterText(find.byType(TextField).at(2), 'not!base32');
    await tester.pumpAndSettle();
    await shot('v04-totp-error');

    // V01 empty + trash empty states.
    final emptyDb = LocketDatabase.memory();
    addTearDown(emptyDb.close);
    await tester.pumpWidget(
      app(VaultPage(database: emptyDb, now: () => fixedNow), tabBar: true),
    );
    await tester.pumpAndSettle();
    await shot('v01-empty');
    await tester.tap(find.text('سطل'));
    await tester.pumpAndSettle();
    await shot('v01-trash-empty');
    // Expire reveal + clipboard auto-clear timers.
    await tester.pump(const Duration(seconds: 61));
  });
}
