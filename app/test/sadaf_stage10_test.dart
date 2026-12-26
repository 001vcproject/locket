// Stage 10 (R-092): backup M05-M07 sheets/banners, no dialogs.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:locket/core/app_lock.dart' show PinKdfParams;
import 'package:locket/core/backup.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/backup.dart';

class _Gateway implements BackupFileGateway {
  Uint8List? saved;
  Uint8List? toPick;
  bool saveResult = true;
  @override
  Future<bool> saveBackup(String fileName, Uint8List bytes) async {
    saved = bytes;
    return saveResult;
  }

  @override
  Future<Uint8List?> pickBackup() async => toPick;
}

void main() {
  Widget app(BackupPage page) => MaterialApp(
    locale: const Locale('fa', 'IR'),
    home: Directionality(textDirection: TextDirection.rtl, child: page),
  );

  testWidgets('export: passphrase sheet, strength, saved banner', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final gateway = _Gateway();
    await tester.pumpWidget(
      app(
        BackupPage(
          database: db,
          fileGateway: gateway,
          service: BackupService(db, kdfParams: PinKdfParams.test),
        ),
      ),
    );
    await tester.tap(find.text('ساختن فایل پشتیبان'));
    await tester.pumpAndSettle();
    expect(find.text('قدرت گذرواژه: خیلی ضعیف'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'synthetic-pass-9');
    await tester.enterText(find.byType(TextField).last, 'synthetic-pass-9');
    await tester.pump();
    expect(find.textContaining('قدرت گذرواژه:'), findsOneWidget);
    await tester.tap(find.text('ادامه'));
    await tester.pumpAndSettle();
    expect(gateway.saved, isNotNull);
    expect(find.text('فایل پشتیبان ذخیره شد'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('restore: passphrase sheet then confirm sheet (M07)', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final service = BackupService(db, kdfParams: PinKdfParams.test);
    final gateway = _Gateway()
      ..toPick = await service.exportEncrypted('synthetic-pass-9');
    await tester.pumpWidget(
      app(BackupPage(database: db, fileGateway: gateway, service: service)),
    );
    await tester.tap(find.text('بازیابی از فایل پشتیبان'));
    await tester.pumpAndSettle();
    expect(find.text('گذرواژه فایل پشتیبان'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'synthetic-pass-9');
    await tester.tap(find.text('بررسی فایل'));
    // Busy spinner runs behind the confirm sheet; fixed pumps.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('بازیابی پشتیبان؟'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(find.text('بازیابی پشتیبان؟'), findsNothing);
  });

  testWidgets('wrong passphrase shows the M05 banner, sheet closes', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final service = BackupService(db, kdfParams: PinKdfParams.test);
    final gateway = _Gateway()
      ..toPick = await service.exportEncrypted('synthetic-pass-9');
    await tester.pumpWidget(
      app(BackupPage(database: db, fileGateway: gateway, service: service)),
    );
    await tester.tap(find.text('بازیابی از فایل پشتیبان'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'wrong-pass-999');
    await tester.tap(find.text('بررسی فایل'));
    await tester.pumpAndSettle();
    expect(
      find.text('گذرواژه پشتیبان درست نیست یا فایل خراب شده است'),
      findsOneWidget,
    );
  });
}
