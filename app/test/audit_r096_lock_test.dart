import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';

void main() {
  test('L-26 moving wall clock forward does not bypass lockout', () async {
    var now = DateTime.utc(2026, 12, 27, 12);
    final lock = AppLockService(
      MemorySecureStore(),
      kdfParams: PinKdfParams.test,
      now: () => now,
    );
    await lock.setupPin('1234');
    await expectLater(lock.unlock('9999'), throwsA(isA<WrongPinException>()));
    now = now.add(const Duration(hours: 2));
    await expectLater(
      lock.unlock('1234'),
      throwsA(isA<PinLockoutException>()),
    );
  });
}
