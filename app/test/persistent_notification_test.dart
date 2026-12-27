import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// R-079/G05: the persistent notification must stay an ongoing,
// silent, IMPORTANCE_MIN (shade-only, no status-bar icon on
// stock Android) notification wired to the Dart calls, and it
// must never touch the passive SMS receiver (R-086).
void main() {
  final handler = File(
    'android/app/src/main/kotlin/ir/locket/locket/'
    'PersistentNotification.kt',
  ).readAsStringSync();
  final mainActivity = File(
    'android/app/src/main/kotlin/ir/locket/locket/MainActivity.kt',
  ).readAsStringSync();
  final reminders = File(
    'android/app/src/main/kotlin/ir/locket/locket/Reminders.kt',
  ).readAsStringSync();

  test('Dart calls have a Kotlin handler on the permissions channel', () {
    expect(mainActivity, contains('"showPersistentNotification"'));
    expect(mainActivity, contains('"hidePersistentNotification"'));
    expect(mainActivity, contains('PersistentNotification.setWanted'));
  });

  test('channel is IMPORTANCE_MIN, silent, no badge', () {
    expect(handler, contains('NotificationManager.IMPORTANCE_MIN'));
    expect(handler, contains('setSound(null, null)'));
    expect(handler, contains('enableVibration(false)'));
    expect(handler, contains('setShowBadge(false)'));
  });

  test('notification is ongoing, silent, min priority, owner copy', () {
    expect(handler, contains('setOngoing(true)'));
    expect(handler, contains('setSilent(true)'));
    expect(handler, contains('PRIORITY_MIN'));
    expect(handler, contains('setContentTitle("لاکت فعال است")'));
    // R-093: real monochrome small icon (never the colour
    // launcher raster = empty square), own layout component,
    // fresh MIN channel with the old one deleted.
    expect(handler, contains('R.drawable.ic_stat_locket'));
    expect(handler, isNot(contains('R.mipmap.ic_launcher')));
    expect(handler, contains('R.layout.notification_status'));
    expect(handler, contains('locket_status_v2'));
    expect(handler, contains('deleteNotificationChannel(OLD_CHANNEL_ID)'));
    expect(handler, contains('setGroupSummary(true)'));
    expect(handler, contains('setContentIntent'));
  });

  test('wanted state persists and restores after boot/update', () {
    expect(handler, contains('restoreIfWanted'));
    expect(reminders, contains('PersistentNotification.restoreIfWanted'));
  });

  test('handler never touches SMS broadcast handling', () {
    for (final banned in [
      'SMS_RECEIVED',
      'abortBroadcast',
      'SmsReceiver',
      'goAsync',
    ]) {
      expect(handler, isNot(contains(banned)), reason: banned);
    }
  });
}
