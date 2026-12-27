// Stage 9 (R-092): Account & sync UI S01-S12. Synthetic data
// only; auth/sync/device logic untouched, appearance only.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart' show MemorySecureStore;
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart' show SadafButton;
import 'package:locket/features/account/auth_page.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/device_service.dart';
import 'package:locket/features/account/devices_page.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_engine.dart';
import 'package:locket/features/account/sync_key_service.dart';
import 'package:material_ui/material_ui.dart';

const _session = AuthSession(
  userId: 'user-1',
  email: 'owner@example.com',
  accessToken: 'synthetic-access',
  refreshToken: 'synthetic-refresh',
  expiresAt: 4102444800,
  sessionId: 'session-1',
);

class _Auth extends AuthService {
  _Auth({this.signedIn = false, this.admin = false, this.configured = true})
    : super(
        config: configured
            ? const AuthConfig(
                url: 'https://example.supabase.co',
                publishableKey: 'synthetic-key',
              )
            : const AuthConfig(url: '', publishableKey: ''),
        store: MemorySecureStore(),
        transport: (method, uri, headers, body) async =>
            const AuthHttpResponse(200, '{}'),
      );
  final bool signedIn;
  final bool admin;
  final bool configured;
  @override
  Future<AuthSession?> restoreSession({bool forceRefresh = false}) async =>
      signedIn ? _session : null;
  @override
  Future<String?> fetchRole(AuthSession session) async =>
      admin ? 'admin' : 'user';
  @override
  Future<String> createInvite(AuthSession session, String email) async =>
      'TEST-1234-ABCD';
}

class _Keys extends SyncKeyService {
  _Keys(this.state) : super(auth: _Auth(signedIn: true));
  final SyncKeyStatus state;
  @override
  Future<SyncKeyStatus> status(AuthSession session) async => state;
  @override
  Future<SyncDataKey?> cachedKey(String userId) async =>
      SyncDataKey(List<int>.filled(32, 7));
}

class _Devices extends DeviceService {
  _Devices() : super(auth: _Auth(signedIn: true), store: MemorySecureStore());
  @override
  Future<void> ensureRegistered(
    AuthSession session, {
    SyncDataKey? dataKey,
  }) async {}
  @override
  Future<List<DeviceInfo>> list(
    AuthSession session, {
    SyncDataKey? dataKey,
  }) async => [
    DeviceInfo(
      id: 'd1',
      platform: 'android',
      createdAt: DateTime.utc(2026, 12, 20),
      lastSeenAt: DateTime.utc(2026, 12, 26, 14),
      label: 'گوشی اندروید',
      isCurrent: true,
    ),
    DeviceInfo(
      id: 'd2',
      platform: 'windows',
      createdAt: DateTime.utc(2026, 12, 20),
      lastSeenAt: DateTime.utc(2026, 12, 25, 18),
      label: 'رایانه ویندوز',
    ),
  ];
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('fa', 'IR'),
  theme: locketTheme(),
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

AuthPage _page({
  bool admin = false,
  SyncKeyStatus state = SyncKeyStatus.ready,
}) => AuthPage(
  key: UniqueKey(),
  service: _Auth(signedIn: true, admin: admin),
  syncKeys: _Keys(state),
  devices: _Devices(),
);

void main() {
  tearDown(() => syncStatus.value = const SyncStatus());

  testWidgets('signed-in admin page: sections, invite, devices row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    syncStatus.value = SyncStatus(
      phase: SyncPhase.idle,
      lastSyncAt: DateTime.utc(2026, 12, 26, 14, 15),
    );
    await tester.pumpWidget(_app(_page(admin: true)));
    await tester.pumpAndSettle();
    expect(find.text('وارد حساب هستید'), findsOneWidget);
    expect(find.text('owner@example.com'), findsOneWidget);
    expect(find.text('وضعیت همگام‌سازی'), findsOneWidget);
    expect(find.textContaining('همه تغییرات فرستاده شده‌اند'), findsOneWidget);
    expect(find.text('رمزنگاری'), findsOneWidget);
    expect(find.text('تغییر رمز عبور حساب'), findsOneWidget);
    expect(find.text('ادمین اصلی'), findsOneWidget);
    // No dialog anywhere on the page.
    expect(find.byType(AlertDialog), findsNothing);

    // Invite: invalid email is an inline field error (S10).
    await tester.tap(find.text('ساختن کد دعوت'));
    await tester.pumpAndSettle();
    expect(find.text('ایمیل دعوت‌شونده را درست وارد کنید.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'guest@example.com');
    await tester.tap(find.text('ساختن کد دعوت'));
    await tester.pumpAndSettle();
    expect(find.text('TEST-1234-ABCD'), findsOneWidget);
    expect(find.text('کپی کردن کد دعوت'), findsOneWidget);

    // Devices is a row that opens S11, not an embedded section.
    await tester.tap(find.text('دستگاه‌ها و نشست‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('گوشی اندروید (همین دستگاه)'), findsOneWidget);
    expect(find.text('خروج از همه دستگاه‌ها'), findsOneWidget);
  });

  testWidgets('change password opens a sheet with inline validation', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_page()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تغییر رمز عبور حساب'));
    await tester.pumpAndSettle();
    expect(find.text('رمز عبور فعلی'), findsOneWidget);
    await tester.tap(find.widgetWithText(SadafButton, 'تغییر رمز عبور'));
    await tester.pumpAndSettle();
    expect(find.text('رمز عبور فعلی را وارد کنید.'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('sync status phases render their honest lines (S05)', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_page()));
    await tester.pumpAndSettle();
    expect(find.textContaining('هنوز همگام‌سازی‌ای'), findsOneWidget);
    syncStatus.value = const SyncStatus(phase: SyncPhase.offline);
    await tester.pumpAndSettle();
    expect(find.textContaining('آفلاین هستید'), findsOneWidget);
    syncStatus.value = const SyncStatus(phase: SyncPhase.idle, pendingCount: 3);
    await tester.pumpAndSettle();
    expect(find.textContaining('۳ تغییر'), findsOneWidget);
    syncStatus.value = const SyncStatus(
      phase: SyncPhase.error,
      errorKind: SyncErrorKind.corrupted,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('خوانا نبود و رد شد'), findsOneWidget);
  });

  testWidgets('encryption locked and unknown states (S06)', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_page(state: SyncKeyStatus.locked)));
    await tester.pumpAndSettle();
    expect(find.text('باز کردن با رمز عبور حساب'), findsOneWidget);
    expect(find.text('باز کردن با کلید بازیابی'), findsOneWidget);

    await tester.pumpWidget(_app(_page(state: SyncKeyStatus.unknownOffline)));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('وضعیت رمزنگاری همگام‌سازی معلوم نشد'),
      findsOneWidget,
    );
    expect(find.text('تلاش دوباره'), findsOneWidget);
  });

  testWidgets('no email promise on register or reset (L-19)', (tester) async {
    await tester.pumpWidget(_app(AuthPage(service: _Auth())));
    await tester.pumpAndSettle();
    expect(find.text('فرستادن دوباره ایمیل تأیید'), findsNothing);
    await tester.tap(find.text('ثبت‌نام'));
    await tester.pumpAndSettle();
    expect(find.text('فرستادن دوباره ایمیل تأیید'), findsNothing);
    await tester.tap(find.text('بازیابی رمز'));
    await tester.pumpAndSettle();
    // No send button: the tab explains the recovery key instead.
    expect(find.text('فرستادن پیوند بازیابی'), findsNothing);
    expect(find.text('فرستادن دوباره ایمیل تأیید'), findsNothing);
    expect(find.textContaining('ایمیلی فرستاده نمی‌شود'), findsOneWidget);
    expect(find.textContaining('کلید بازیابی'), findsWidgets);
  });

  testWidgets('unconfigured account page is just the banner (S04)', (
    tester,
  ) async {
    await tester.pumpWidget(_app(AuthPage(service: _Auth(configured: false))));
    await tester.pumpAndSettle();
    expect(find.text('همگام‌سازی در این نسخه تنظیم نشده است.'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('device menu is a sheet with rename and remove (S12)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(DevicesPage(service: _Auth(signedIn: true), devices: _Devices())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('رایانه ویندوز'));
    await tester.pumpAndSettle();
    expect(find.text('گزینه‌های رایانه ویندوز'), findsOneWidget);
    expect(find.text('تغییر نام'), findsOneWidget);
    expect(find.text('حذف این دستگاه'), findsOneWidget);
    await tester.tap(find.text('حذف این دستگاه'));
    await tester.pumpAndSettle();
    expect(find.text('حذف «رایانه ویندوز»؟'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
  });

  testWidgets('signed-out devices page offers the account page (S11)', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(DevicesPage(service: _Auth(), devices: _Devices())),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('اول از صفحه حساب کاربری وارد حسابتان شوید'),
      findsOneWidget,
    );
    expect(find.text('حساب کاربری'), findsWidgets);
  });
}
