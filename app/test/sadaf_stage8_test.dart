// Stage 8 Entry (R-092): E01-E06 UI, locket-opens motion.
// Logic (PIN/fingerprint/lockout/onboarding gate) is covered by
// app_lock/biometric/beta1 tests; here the Sadaf surfaces only.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/entry.dart';
import 'package:locket/design/surfaces.dart';
import 'package:locket/features/lock.dart';
import 'package:locket/features/onboarding/onboarding_page.dart';
import 'package:locket/features/onboarding/permissions.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

Widget _wrap(Widget child, {bool reduceMotion = false, Key? key}) =>
    MaterialApp(
      key: key,
      debugShowCheckedModeBanner: false,
      theme: locketTheme(),
      locale: const Locale('fa', 'IR'),
      builder: (context, c) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: Directionality(textDirection: TextDirection.rtl, child: c!),
      ),
      home: child,
    );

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

void main() {
  testWidgets('emblem closed and opening halves render', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const Scaffold(
          body: Column(children: [SadafEmblem(), SadafEmblem(open: 0.6)]),
        ),
      ),
    );
    expect(find.byType(SadafEmblem), findsNWidgets(2));
    expect(find.byIcon(Icons.lock_outline), findsWidgets);
  });

  testWidgets('locket opens route reveals destination; reduced cuts', (
    tester,
  ) async {
    for (final reduce in [false, true]) {
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                  SadafLocketOpensRoute(
                    builder: (_) =>
                        const Scaffold(body: Center(child: Text('خانه'))),
                  ),
                  (r) => false,
                ),
                child: const Text('باز کن'),
              ),
            ),
          ),
          reduceMotion: reduce,
          key: ValueKey(reduce),
        ),
      );
      await tester.tap(find.text('باز کن'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      if (!reduce) {
        // Mid-motion: emblem halves over the destination.
        expect(find.byType(SadafEmblem), findsOneWidget);
      }
      await tester.pumpAndSettle();
      expect(find.text('خانه'), findsOneWidget);
      expect(find.byType(SadafEmblem), findsNothing);
    }
  });

  testWidgets('keypad hides fingerprint slot when unavailable', (tester) async {
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: SadafKeypad(onDigit: (_) {}, onBackspace: () {}),
        ),
      ),
    );
    expect(find.byIcon(Icons.fingerprint), findsNothing);
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: SadafKeypad(
            onDigit: (_) {},
            onBackspace: () {},
            onBiometric: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.fingerprint), findsOneWidget);
  });

  testWidgets('PIN setup mismatch keeps Sadaf error state', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = testLockService(MemorySecureStore());
    await tester.pumpWidget(
      _wrap(
        PinLockPage(
          lockService: service,
          onboardingGate: false,
          openDatabase: (_) async => LocketDatabase.memory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('لاکت'), findsOneWidget);
    expect(find.text('رمز ورود بسازید'), findsOneWidget);
    expect(find.text('۴ رقم'), findsOneWidget);
    for (final d in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(d).last);
      await tester.pump();
    }
    expect(find.text('رمز را دوباره وارد کنید'), findsOneWidget);
    for (final d in ['۹', '۹', '۹', '۹']) {
      await tester.tap(find.text(d).last);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('دو رمز یکسان نیستند، از اول تلاش کنید'), findsOneWidget);
    expect(find.text('رمز ورود بسازید'), findsOneWidget);
  });

  testWidgets('welcome is step 1 of 4, then permissions step 2', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await tester.pumpWidget(
      _wrap(OnboardingPage(database: db, permissions: _Perms(), onDone: () {})),
    );
    await tester.pumpAndSettle();
    expect(find.text('گام ۱ از ۴'), findsOneWidget);
    expect(find.text('به لاکت خوش آمدید'), findsOneWidget);
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();
    expect(find.text('گام ۲ از ۴'), findsOneWidget);
    expect(find.text('دسترسی‌های لازم'), findsWidgets);
    expect(find.text('لازم است'), findsWidgets);
  });
}
