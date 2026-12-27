// R-095 Claude audit fixes: regression tests for the critical
// and high findings that are unit-testable (C1 swipe label, C2
// mobile-sender guard, C3 native clipboard clear, C4 keyboard
// activation, H1 attempt counter, H3 digit-roll text scaling).
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/design/components.dart';
import 'package:locket/design/figure.dart';
import 'package:locket/features/accounting/sms_parser.dart';
import 'package:locket/features/vault/password_tools.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child, {double textScale = 1}) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(body: child),
    ),
  ),
);

void main() {
  testWidgets('C1: dragging right reveals the done label, not snooze', (
    tester,
  ) async {
    var done = 0;
    var snoozed = 0;
    await tester.pumpWidget(
      _wrap(
        SadafSwipeRow(
          onDone: () => done++,
          onSnooze: () => snoozed++,
          doneLabel: 'تأیید',
          snoozeLabel: 'رد',
          child: const SadafRow(title: 'فرستنده'),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('فرستنده')),
    );
    await gesture.moveBy(const Offset(120, 0));
    await tester.pump();
    // The label the owner sees mid-drag must be the action that
    // releasing will execute.
    expect(find.text('تأیید'), findsOneWidget);
    expect(find.text('رد'), findsNothing);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(done, 1);
    expect(snoozed, 0);

    final gesture2 = await tester.startGesture(
      tester.getCenter(find.text('فرستنده')),
    );
    await gesture2.moveBy(const Offset(-120, 0));
    await tester.pump();
    expect(find.text('رد'), findsOneWidget);
    expect(find.text('تأیید'), findsNothing);
    await gesture2.up();
    await tester.pumpAndSettle();
    expect(snoozed, 1);
  });

  test('C2: personal mobile senders are never confident', () {
    const body =
        'بلوبانک\n'
        'واریز به حساب\n'
        'مبلغ ۲٬۵۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
        'موجودی: ۱۲٬۵۰۰٬۰۰۰ ریال';
    for (final sender in [
      '09123456789',
      '+989123456789',
      '00989123456789',
      '989123456789',
      '۰۹۱۲۳۴۵۶۷۸۹',
      '+98 912 345 6789',
    ]) {
      expect(isPersonalMobileSender(sender), isTrue, reason: sender);
      expect(
        identifyBankConfidently(sender: sender, body: body).confident,
        isFalse,
        reason: sender,
      );
    }
    // Bank short codes and alphanumeric IDs are untouched (R-094).
    for (final sender in ['30001234', 'BluBank', 'BankMellat', '90006503']) {
      expect(isPersonalMobileSender(sender), isFalse, reason: sender);
    }
    // Audit L-01: a numeric sender with a copied bank header is
    // a display guess only, never confident.
    expect(
      identifyBankConfidently(sender: '30001234', body: body).confident,
      isFalse,
    );
  });

  test('C3: native clear runs without a clipboard read', () async {
    var reads = 0;
    var nativeClears = 0;
    String? stored;
    final clip = VaultClipboard(
      read: () async {
        reads++;
        return null; // Android 10+ unfocused read
      },
      write: (v) async => stored = v,
      nativeClear: () async {
        nativeClears++;
        stored = '';
        return true;
      },
    );
    await clip.copy('synthetic-secret', clearAfter: Duration.zero);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(nativeClears, 1);
    expect(reads, 0);
    expect(stored, '');
  });

  testWidgets('C4: Enter and Space activate a focused button', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      _wrap(SadafButton(label: 'ادامه', onTap: () => taps++)),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(taps, 2);
  });

  test('H1: failed attempt counter persists before unwrap result', () async {
    final store = MemorySecureStore();
    final service = AppLockService(store, kdfParams: PinKdfParams.test);
    await service.setupPin('1357');
    await expectLater(
      service.unlock('9999'),
      throwsA(isA<WrongPinException>()),
    );
    final state = await service.state() as AppLockLocked;
    expect(state.failedAttempts, 1);
    expect(state.lockedUntil, isNotNull);
  });

  testWidgets('H3: digit roll grows with text scale, no clipping error', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(const SadafDigitRoll(figure: '۱۲۳٬۴۵۶'), textScale: 1),
    );
    final normal = tester.getSize(find.byType(SadafDigitRoll));
    await tester.pumpWidget(
      _wrap(const SadafDigitRoll(figure: '۱۲۳٬۴۵۶'), textScale: 2),
    );
    await tester.pumpAndSettle();
    final large = tester.getSize(find.byType(SadafDigitRoll));
    expect(large.height, greaterThan(normal.height * 1.8));
    expect(large.width, greaterThan(normal.width * 1.5));
    expect(tester.takeException(), isNull);
  });
}
