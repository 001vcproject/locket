// Stage 8 capture (R-092): Entry E01-E06 + locket-opens frames.
// Inert unless LOCKET_CAPTURE_DIR is set. Real Vazirmatn loaded.
// Synthetic data only; no prototype sample data.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/entry.dart';
import 'package:locket/design/tokens.dart' show SadafAmbient;
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/accounting/sms_import.dart';
import 'package:locket/features/accounting/sms_inbox.dart' show RawSms;
import 'package:locket/features/lock.dart';
import 'package:locket/features/onboarding/onboarding_page.dart';
import 'package:locket/features/onboarding/permissions.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

class _Perms implements PermissionsPlatform {
  @override
  Future<PermissionStatus> status() async => const PermissionStatus(
    sms: false,
    notifications: false,
    exactAlarm: false,
    batteryExempt: false,
    manufacturer: 'Xiaomi',
    isXiaomi: true,
    supported: true,
  );
  @override
  Future<bool> requestSms() async => true;
  @override
  Future<bool> requestNotifications() async => true;
  @override
  Future<void> openExactAlarmSettings() async {}
  @override
  Future<void> requestBatteryExemption() async {}
  @override
  Future<bool> openAutostartSettings() async => true;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> setPersistentNotification(bool show) async {}
}

class _SlowInbox implements SmsInboxProvider {
  @override
  Future<int?> count({required DateTime since}) async => 480;
  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async {
    if (offset == 0) {
      return [
        for (var i = 0; i < limit; i++)
          RawSms(
            sender: '5000',
            body:
                'بانک پاسارگاد\nخرید ${1000 + i} ریال\n'
                'مانده ${9000000 + i} ریال',
            receivedAt: DateTime.now().subtract(Duration(minutes: i)),
          ),
      ];
    }
    await Future<void>.delayed(const Duration(seconds: 30));
    return const [];
  }
}

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('sadaf stage8 captures', (tester) async {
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
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );

    final db = LocketDatabase.memory();
    addTearDown(db.close);

    // E01 PIN setup.
    await tester.pumpWidget(
      app(
        PinLockPage(
          lockService: testLockService(MemorySecureStore()),
          onboardingGate: false,
          openDatabase: (_) async => LocketDatabase.memory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('e01-pin-setup');

    // E02 unlock (PIN already set in the fake store).
    final unlockService = testLockService(MemorySecureStore());
    await unlockService.setupPin('1234');
    await tester.pumpWidget(
      app(
        PinLockPage(
          lockService: unlockService,
          onboardingGate: false,
          openDatabase: (_) async => LocketDatabase.memory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('e02-unlock');

    // Locket opens mid-motion frames over a plain destination.
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                SadafLocketOpensRoute(
                  builder: (_) => const Scaffold(
                    backgroundColor: Colors.transparent,
                    body: SadafAmbient(child: Center(child: Text('خانه'))),
                  ),
                ),
                (r) => false,
              ),
              child: const Text('باز کن'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pump();
    for (final (name, ms) in [
      ('opens-1', 150),
      ('opens-2', 250),
      ('opens-3', 300),
    ]) {
      await tester.pump(Duration(milliseconds: ms));
      await shot(name);
    }
    await tester.pumpAndSettle();

    // E03 welcome -> E04 permissions.
    await tester.pumpWidget(
      app(OnboardingPage(database: db, permissions: _Perms(), onDone: () {})),
    );
    await tester.pumpAndSettle();
    await shot('e03-welcome');
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();
    await shot('e04-permissions');

    // E05 account step.
    await tester.pumpWidget(
      app(
        OnboardingPage(
          database: db,
          permissions: _Perms(),
          authService: AuthService(store: MemorySecureStore()),
          startStep: 1,
          onDone: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await shot('e05-account');

    // E06 scan progress (slow synthetic inbox).
    await tester.pumpWidget(
      app(
        OnboardingPage(
          database: db,
          permissions: _Perms(),
          importProvider: _SlowInbox(),
          startStep: 2,
          onDone: () {},
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await shot('e06-scan');
    // Flush the stalled-import timers before teardown.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 4));
  });
}
