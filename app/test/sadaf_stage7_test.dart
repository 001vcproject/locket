// Stage 7 Vault (R-092): Sadaf surface behaviour. Synthetic
// fake secrets only; TOTP code from real logic at a fixed clock.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/vault/password_tools.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:material_ui/material_ui.dart';

const _fakeSecret = 'synthetic-fake-secret-71';

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  late LocketDatabase db;
  late VaultService vault;

  setUp(() {
    db = LocketDatabase.memory();
    vault = VaultService(db);
  });
  tearDown(() => db.close());

  testWidgets('home: chips, TOTP strip, rows, add sheet kinds', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      username: 'meelad@work.example',
      secret: _fakeSecret,
      favorite: true,
    );
    await vault.create(
      kind: VaultKind.totp,
      title: 'حساب فروشگاه',
      secret: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
    );
    await tester.pumpWidget(
      _app(VaultPage(database: db, now: () => DateTime.utc(2026, 12, 26))),
    );
    await tester.pumpAndSettle();
    expect(find.text('گاوصندوق'), findsOneWidget);
    expect(find.text('کدهای یک‌بارمصرف'), findsOneWidget);
    expect(find.text('••••••••'), findsOneWidget);
    expect(find.textContaining(_fakeSecret), findsNothing);

    await tester.tap(find.text('رمزها'));
    await tester.pumpAndSettle();
    expect(find.text('حساب فروشگاه'), findsNothing);
    await tester.tap(find.text('همه'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('افزودن'));
    await tester.pumpAndSettle();
    expect(find.text('رمز جدید'), findsOneWidget);
    expect(find.text('توکن جدید'), findsOneWidget);
    expect(find.text('کد یک‌بارمصرف جدید'), findsOneWidget);
  });

  testWidgets('detail: frost reveal, copy check, menu trash sheet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final mail = await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      username: 'meelad@work.example',
      secret: _fakeSecret,
      url: 'https://mail.work.example',
    );
    final clipboard = VaultClipboard(write: (_) async {}, read: () async => '');
    await tester.pumpWidget(
      _app(
        VaultDetailPage(
          service: vault,
          itemId: mail.item.id,
          clipboard: clipboard,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('••••••••'), findsOneWidget);
    expect(find.text(_fakeSecret), findsNothing);

    await tester.tap(find.byTooltip('نمایش'));
    await tester.pumpAndSettle();
    expect(find.text(_fakeSecret), findsOneWidget);
    expect(find.textContaining('ثانیه خودش پنهان می‌شود'), findsOneWidget);

    await tester.tap(find.text('کپی رمز عبور'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.check), findsOneWidget);
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('گزینه‌ها'));
    await tester.pumpAndSettle();
    expect(find.text('افزودن به علاقه‌مندی‌ها'), findsOneWidget);
    await tester.tap(find.text('انتقال به سطل'));
    await tester.pumpAndSettle();
    expect(find.text('انتقال به سطل؟'), findsOneWidget);
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect((await vault.list()).length, 1);
    // Expire reveal + clipboard auto-clear timers.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('editor: details expander keeps optional fields', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(VaultEditorPage(service: vault)));
    await tester.pumpAndSettle();
    expect(find.text('رمز عبور جدید'), findsOneWidget);
    expect(find.text('جزئیات بیشتر'), findsOneWidget);
    expect(find.text('نشانی (اختیاری)'), findsNothing);
    await tester.tap(find.text('جزئیات بیشتر'));
    await tester.pumpAndSettle();
    expect(find.text('نشانی (اختیاری)'), findsOneWidget);
    expect(find.text('علاقه‌مندی'), findsOneWidget);
  });
}
