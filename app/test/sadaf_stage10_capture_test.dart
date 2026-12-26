// Stage 10 capture (R-092): More/settings/backup M01-M08 + sheet
// frames. Inert unless LOCKET_CAPTURE_DIR is set. Real Vazirmatn
// loaded. Synthetic data only; no prototype sample data.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart'
    show AppLockService, MemorySecureStore, PinKdfParams;
import 'package:locket/core/biometric.dart';
import 'package:locket/core/backup.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/tokens.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/backup.dart';
import 'package:locket/features/gallery.dart';
import 'package:locket/features/more.dart';
import 'package:material_ui/material_ui.dart';

class _Auth extends AuthService {
  _Auth()
    : super(
        config: const AuthConfig(
          url: 'https://example.supabase.co',
          publishableKey: 'synthetic-key',
        ),
        store: MemorySecureStore(),
        transport: (method, uri, headers, body) async =>
            const AuthHttpResponse(200, '{}'),
      );
  @override
  Future<AuthSession?> restoreSession({bool forceRefresh = false}) async =>
      const AuthSession(
        userId: 'user-1',
        email: 'owner@example.com',
        accessToken: 'synthetic-access',
        refreshToken: 'synthetic-refresh',
        expiresAt: 4102444800,
        sessionId: 'session-1',
      );
}

class _Probe implements BiometricProbe {
  @override
  Future<BiometricAvailability> availability() async =>
      BiometricAvailability.available;
}

class _Gateway implements BackupFileGateway {
  Uint8List? toPick;
  @override
  Future<bool> saveBackup(String fileName, Uint8List bytes) async => true;
  @override
  Future<Uint8List?> pickBackup() async => toPick;
}

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage10 captures', (tester) async {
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

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var seq = 0;
    Widget app(Widget child) => RepaintBoundary(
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
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SadafAmbient(child: child),
        ),
      ),
    );

    final db = LocketDatabase.memory();
    addTearDown(db.close);
    pendingSmsSenders.value = 2;
    openDiscrepancies.value = 1;
    addTearDown(() {
      pendingSmsSenders.value = 0;
      openDiscrepancies.value = 0;
    });

    // M01 more (signed in, real email) + scrolled tail.
    await tester.pumpWidget(
      app(
        Scaffold(
          body: MorePage(authService: _Auth(), database: db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('m01-more');
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();
    await shot('m01-more-tail');

    // M02 settings list + every group.
    await tester.pumpWidget(app(const SettingsPage()));
    await tester.pumpAndSettle();
    await shot('m02-settings');
    for (final id in [
      'account',
      'security',
      'accounting',
      'notifications',
      'sync',
      'look',
      'about',
    ]) {
      await tester.pumpWidget(
        app(SettingsGroupPage(groupId: id, authService: _Auth())),
      );
      await tester.pumpAndSettle();
      await shot('m02-$id');
    }

    // M03 choice sheet frames (motion) + settled.
    await tester.pumpWidget(app(const SettingsGroupPage(groupId: 'security')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قفل خودکار'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    await shot('sheet-1');
    await tester.pump(const Duration(milliseconds: 160));
    await shot('sheet-2');
    await tester.pumpAndSettle();
    await shot('m03-choice');
    await tester.tap(find.text('۱ دقیقه'));
    await tester.pumpAndSettle();

    // M04 PIN confirm sheet via a fake available fingerprint.
    final lock = AppLockService(
      MemorySecureStore(),
      kdfParams: PinKdfParams.test,
      biometricSlot: MemorySecureStore(),
      biometricProbe: _Probe(),
    );
    await lock.setupPin('1234');
    await tester.pumpWidget(
      app(SettingsGroupPage(groupId: 'security', lockService: lock)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SadafSwitch).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shot('m04-pin-confirm');
    await tester.tap(find.byType(TextField));
    await tester.pump(const Duration(milliseconds: 300));
    // M05 backup + M06 passphrase sheets + M07 confirm.
    final service = BackupService(db, kdfParams: PinKdfParams.test);
    final gateway = _Gateway()
      ..toPick = await service.exportEncrypted('synthetic-pass-9');
    await tester.pumpWidget(
      app(BackupPage(database: db, fileGateway: gateway, service: service)),
    );
    await tester.pumpAndSettle();
    await shot('m05-backup');
    await tester.tap(find.text('ساختن فایل پشتیبان'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shot('m06-create');
    await tester.enterText(find.byType(TextField).first, 'synthetic-pass-9');
    await tester.enterText(find.byType(TextField).last, 'synthetic-pass-9');
    await tester.pump();
    await shot('m06-strength');
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();
    await shot('m05-saved');
    await tester.tap(find.text('بازیابی از فایل پشتیبان'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shot('m06-restore');
    await tester.enterText(find.byType(TextField).first, 'synthetic-pass-9');
    await tester.tap(find.text('بررسی فایل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shot('m07-confirm');
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();

    // M08 gallery.
    await tester.pumpWidget(app(const ComponentGalleryPage()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shot('m08-gallery');
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await shot('m08-gallery-2');
  });
}
