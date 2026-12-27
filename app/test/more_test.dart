import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:locket/core/app_version.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/design/components.dart';
import 'package:locket/features/lock.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/more.dart';

import 'lock_test_support.dart';

Widget wrap(Widget child) => MaterialApp(
  locale: const Locale('fa', 'IR'),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('more is a launcher: account, modules, groups (M01)', (
    tester,
  ) async {
    int? tab;
    await tester.pumpWidget(wrap(MorePage(onGoToTab: (i) => tab = i)));
    await tester.pumpAndSettle();
    // No sample name: signed-out card invites sign-in.
    expect(find.text('میلاد'), findsNothing);
    expect(find.text('حساب لاکت'), findsOneWidget);
    expect(find.text('همه‌ی بخش‌ها'), findsOneWidget);
    await tester.tap(find.text('دفترچه'));
    expect(tab, 2);
    await tester.scrollUntilVisible(find.text('امنیت و قفل'), 300);
    await tester.tap(find.text('امنیت و قفل'));
    await tester.pumpAndSettle();
    expect(find.text('ورود با اثر انگشت'), findsOneWidget);
    expect(find.text('قفل خودکار'), findsOneWidget);
  });

  testWidgets('settings group list opens each group page (M02)', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const SettingsPage()));
    expect(find.text('همه تنظیمات برنامه'), findsOneWidget);
    await tester.tap(find.text('حسابداری'));
    await tester.pumpAndSettle();
    // HANDOFF entry points live in Settings -> accounting.
    expect(find.text('فرستنده‌های پیامک'), findsOneWidget);
    expect(find.text('وارد کردن سه ماه اخیر'), findsOneWidget);
    expect(find.text('بازبینی مغایرت‌ها'), findsOneWidget);
  });

  testWidgets('choice sheet sets auto-lock (M03)', (tester) async {
    addTearDown(() => autoLockSetting.value = '۵ دقیقه');
    await tester.pumpWidget(wrap(const SettingsGroupPage(groupId: 'security')));
    await tester.tap(find.text('قفل خودکار'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('۱۵ دقیقه'));
    await tester.pumpAndSettle();
    expect(autoLockSetting.value, '۱۵ دقیقه');
  });

  testWidgets('settings toggles hold shared values', (tester) async {
    fingerprintFallbackSetting.value = true;
    addTearDown(() => fingerprintFallbackSetting.value = true);
    await tester.pumpWidget(wrap(const SettingsGroupPage(groupId: 'security')));
    final before = tester.widget<SadafSwitch>(find.byType(SadafSwitch).first);
    await tester.tap(find.byType(SadafSwitch).first);
    await tester.pumpAndSettle();
    expect(fingerprintFallbackSetting.value, isNot(before.value));
  });

  testWidgets('text-size choice applies in settings (audit)', (tester) async {
    addTearDown(() => textScalePercentSetting.value = null);
    await tester.pumpWidget(wrap(const SettingsGroupPage(groupId: 'look')));
    await tester.tap(find.text('۲۰۰٪'));
    await tester.pumpAndSettle();
    final scaler = MediaQuery.of(tester.element(find.text('اندازه متن')))
        .textScaler;
    expect(scaler.scale(10), 20);
  });

  testWidgets('six-digit PIN lock needs all six digits (step 4.2)', (
    tester,
  ) async {
    final service = testLockService(MemorySecureStore());
    await service.setupPin('123456');
    await tester.pumpWidget(
      wrap(
        PinLockPage(
          onboardingGate: false,
          lockService: service,
          openDatabase: (_) async => LocketDatabase.memory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
    for (final d in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    // Four digits do not unlock a six-digit PIN.
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
    for (final d in ['۵', '۶']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('رمز ورود را وارد کنید'), findsNothing);
  });

  testWidgets('about shows the real version; seven taps open gallery (M08)', (
    tester,
  ) async {
    textScalePercentSetting.value = null;
    await tester.pumpWidget(wrap(const SettingsGroupPage(groupId: 'about')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('نسخه'));
    expect(find.textContaining('۱٫۲٫۱'), findsOneWidget);
    for (var i = 0; i < 7; i++) {
      await tester.tap(find.text('نسخه'));
      await tester.pump(const Duration(milliseconds: 60));
    }
    // Gallery shows a loading spinner state; fixed pumps.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('گالری کامپوننت‌ها'), findsOneWidget);
  });

  test('shown version matches pubspec (no stale hardcoded version)', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(
      r'^version:\s*([0-9.]+)\+',
      multiLine: true,
    ).firstMatch(pubspec);
    expect(match?.group(1), locketVersion);
  });

  testWidgets('audit: reduce transparency/motion toggles take effect', (
    tester,
  ) async {
    reduceTransparencySetting.value = false;
    reduceMotionSetting.value = false;
    addTearDown(() {
      reduceTransparencySetting.value = false;
      reduceMotionSetting.value = false;
    });
    await tester.pumpWidget(wrap(const SettingsGroupPage(groupId: 'look')));
    await tester.tap(find.text('کاهش شفافیت'));
    await tester.pumpAndSettle();
    expect(reduceTransparencySetting.value, isTrue);
    await tester.tap(find.text('کاهش حرکت'));
    await tester.pumpAndSettle();
    expect(reduceMotionSetting.value, isTrue);
  });

  testWidgets('audit: settings choices survive leaving Settings', (
    tester,
  ) async {
    fingerprintFallbackSetting.value = true;
    addTearDown(() {
      fingerprintFallbackSetting.value = true;
      textScalePercentSetting.value = null;
    });
    await tester.pumpWidget(wrap(const MorePage()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('امنیت و قفل'), 300);
    await tester.tap(find.text('امنیت و قفل'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(SadafSwitch).first);
    await tester.pumpAndSettle();
    expect(fingerprintFallbackSetting.value, isFalse);
    await tester.tap(find.byIcon(Icons.chevron_left).first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('امنیت و قفل'), 300);
    await tester.tap(find.text('امنیت و قفل'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<SadafSwitch>(find.byType(SadafSwitch).first).value,
      isFalse,
    );
  });

  testWidgets('pending senders badge shows in accounting settings', (
    tester,
  ) async {
    pendingSmsSenders.value = 2;
    addTearDown(() => pendingSmsSenders.value = 0);
    await tester.pumpWidget(
      wrap(const SettingsGroupPage(groupId: 'accounting')),
    );
    await tester.pumpAndSettle();
    expect(find.text('۲ تازه'), findsOneWidget);
  });
}
