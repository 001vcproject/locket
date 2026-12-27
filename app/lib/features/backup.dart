import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/backup.dart';
import '../core/db/database.dart';
import '../core/jalali.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings_store.dart';
import '../design/accounting_ui.dart';
import '../design/components.dart';
import '../design/surfaces.dart';
import '../design/tokens.dart';

/// File save/pick seam so widget tests fake the platform dialogs.
abstract interface class BackupFileGateway {
  /// Returns true when the user saved the file, false on cancel.
  Future<bool> saveBackup(String fileName, Uint8List bytes);

  /// Returns the picked file bytes, or null on cancel.
  Future<Uint8List?> pickBackup();
}

class PlatformBackupFileGateway implements BackupFileGateway {
  const PlatformBackupFileGateway();

  @override
  Future<bool> saveBackup(String fileName, Uint8List bytes) async {
    // Phase-9 audit: the native dialog deactivates the Windows
    // window; suppress auto-lock while it is open.
    autoLockSuppressed.value = true;
    try {
      return await _save(fileName, bytes);
    } finally {
      autoLockSuppressed.value = false;
    }
  }

  Future<bool> _save(String fileName, Uint8List bytes) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'ذخیره پشتیبان لاکت',
      fileName: fileName,
      bytes: bytes,
    );
    return uri != null;
  }

  @override
  Future<Uint8List?> pickBackup() async {
    autoLockSuppressed.value = true;
    try {
      return await _pick();
    } finally {
      autoLockSuppressed.value = false;
    }
  }

  Future<Uint8List?> _pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: [BackupService.fileExtension],
    );
    if (file == null) return null;
    // R-097 M15: reject by declared size before reading, and
    // stream with a hard cap when the picker does not know the
    // size, so a huge file never lands in memory whole.
    final known = file.lengthSync();
    if (known != null && known > BackupService.maxFileBytes) {
      throw const BackupException(
        BackupErrorKind.corrupted,
        'Backup file is too large.',
      );
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in file.readAsByteStream()) {
      builder.add(chunk);
      if (builder.length > BackupService.maxFileBytes) {
        throw const BackupException(
          BackupErrorKind.corrupted,
          'Backup file is too large.',
        );
      }
    }
    return builder.takeBytes();
  }
}

/// Backup/export and restore page (R-048, step 4.4). Replaces the
/// sample backup screen. The backup passphrase is separate from the
/// app PIN and is explained as such; restore warns that it replaces
/// current data before anything is written.
class BackupPage extends StatefulWidget {
  const BackupPage({super.key, this.database, this.fileGateway, this.service});

  final LocketDatabase? database;
  final BackupFileGateway? fileGateway;

  /// Test seam: cheap-KDF service over an in-memory database.
  final BackupService? service;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;

  /// Last result as an inline banner (M05 saved/cancel/fail/
  /// wrong/bad/newer/restored states), not a transient snack.
  (String, SadafTone)? _result;

  BackupService? get _service =>
      widget.service ??
      (widget.database == null ? null : BackupService(widget.database!));

  BackupFileGateway get _gateway =>
      widget.fileGateway ?? const PlatformBackupFileGateway();

  @override
  Widget build(BuildContext context) => SadafPage(
    title: 'پشتیبان‌گیری و خروجی',
    children: [
      Text(
        'پشتیبان رمزنگاری‌شده',
        style: sadafText(SadafType.title, FontWeight.w800),
      ),
      const SizedBox(height: SadafSpace.s2),
      Text(
        'یک فایل پشتیبان از داده‌های لاکت می‌سازد که فقط با '
        'گذرواژه پشتیبان باز می‌شود. این گذرواژه جدا از رمز '
        'قفل برنامه است و اگر فراموش شود، فایل پشتیبان '
        'دیگر قابل بازیابی نیست؛ آن را جای امن نگه دارید.',
        style: sadafText(SadafType.body, FontWeight.w400, SadafColor.ink2),
      ),
      if (_result != null) ...[
        const SizedBox(height: SadafSpace.s4),
        SadafBanner(
          text: _result!.$1,
          tone: _result!.$2,
          icon: _result!.$2 == SadafTone.pos
              ? Icons.check_circle_outline
              : Icons.info_outline,
        ),
      ],
      const SizedBox(height: SadafSpace.s5),
      SadafButton(
        label: 'ساختن فایل پشتیبان',
        loading: _busy,
        onTap: _busy ? null : _export,
      ),
      const SizedBox(height: SadafSpace.s3),
      SadafButton(
        label: 'بازیابی از فایل پشتیبان',
        kind: SadafButtonKind.secondary,
        onTap: _busy ? null : _restore,
      ),
    ],
  );

  void _show(String message, [SadafTone tone = SadafTone.neg]) {
    if (mounted) setState(() => _result = (message, tone));
  }

  String _errorText(BackupException e) => switch (e.kind) {
    BackupErrorKind.wrongPassphrase =>
      'گذرواژه پشتیبان درست نیست یا فایل خراب شده است',
    BackupErrorKind.corrupted => 'این فایل پشتیبان لاکت نیست یا خراب شده است',
    BackupErrorKind.unsupportedVersion =>
      'این پشتیبان با نسخه تازه‌تری از لاکت ساخته شده است',
    BackupErrorKind.incompatible =>
      'ساختار این فایل پشتیبان با این نسخه از لاکت سازگار نیست',
    BackupErrorKind.weakPassphrase => 'گذرواژه پشتیبان خیلی کوتاه است',
  };

  Future<void> _export() async {
    final service = _service;
    if (service == null) {
      _show('دیتابیس هنوز باز نشده است');
      return;
    }
    final passphrase = await showSadafSheet<String>(
      context,
      semanticLabel: 'گذرواژه پشتیبان',
      child: const _PassphraseSheet(exportMode: true),
    );
    if (passphrase == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await service.exportEncrypted(passphrase);
      final saved = await _gateway.saveBackup(
        service.suggestedFileName(),
        bytes,
      );
      saved
          ? _show('فایل پشتیبان ذخیره شد', SadafTone.pos)
          : _show('ذخیره پشتیبان لغو شد', SadafTone.warn);
    } on BackupException catch (e) {
      _show(_errorText(e));
    } catch (_) {
      _show('ساختن پشتیبان انجام نشد');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final service = _service;
    if (service == null) {
      _show('دیتابیس هنوز باز نشده است');
      return;
    }
    final Uint8List? bytes;
    try {
      bytes = await _gateway.pickBackup();
    } on BackupException catch (e) {
      _show(_errorText(e));
      return;
    }
    if (bytes == null || !mounted) return;
    final passphrase = await showSadafSheet<String>(
      context,
      semanticLabel: 'گذرواژه فایل پشتیبان',
      child: const _PassphraseSheet(exportMode: false),
    );
    if (passphrase == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final summary = await service.inspect(bytes, passphrase);
      if (!mounted) return;
      final date = jalaliFromGregorian(summary.createdAt.toLocal());
      final confirmed = await showSadafSheet<bool>(
        context,
        semanticLabel: 'بازیابی پشتیبان؟',
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'بازیابی پشتیبان؟',
                style: sadafText(SadafType.title, FontWeight.w800),
              ),
              const SizedBox(height: SadafSpace.s2),
              Text(
                'این پشتیبان در ${toPersianDigits('${date.day}')} '
                '${date.monthName} ${toPersianDigits('${date.year}')} ساخته '
                'شده و ${toPersianDigits('${summary.rowCount}')} رکورد دارد. '
                'بازیابی، داده‌های فعلی لاکت را با داده‌های این فایل '
                'جایگزین می‌کند و برگشت‌پذیر نیست.',
                style: sadafText(
                  SadafType.body,
                  FontWeight.w400,
                  SadafColor.ink2,
                ),
              ),
              const SizedBox(height: SadafSpace.s4),
              SadafButton(
                label: 'بازیابی کن',
                kind: SadafButtonKind.danger,
                onTap: () => Navigator.of(context).pop(true),
              ),
              const SizedBox(height: SadafSpace.s2),
              SadafButton(
                label: 'انصراف',
                kind: SadafButtonKind.secondary,
                onTap: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true || !mounted) return;
      await service.restore(bytes, passphrase);
      // Restored settings apply immediately (step 4.5).
      await SettingsPersistence.reload();
      _show('پشتیبان بازیابی شد', SadafTone.pos);
    } on BackupException catch (e) {
      _show(_errorText(e));
    } catch (_) {
      _show('بازیابی پشتیبان انجام نشد');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// Passphrase entry for export (with confirmation + strength hint)
/// or restore (single entry). Returns the passphrase or null.
class _PassphraseSheet extends StatefulWidget {
  const _PassphraseSheet({required this.exportMode});
  final bool exportMode;

  @override
  State<_PassphraseSheet> createState() => _PassphraseSheetState();
}

class _PassphraseSheetState extends State<_PassphraseSheet> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strength = backupPassphraseStrength(_first.text);
    final strengthLabels = ['خیلی ضعیف', 'ضعیف', 'متوسط', 'قوی'];
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.exportMode ? 'گذرواژه پشتیبان' : 'گذرواژه فایل پشتیبان',
            style: sadafText(SadafType.title, FontWeight.w800),
          ),
          const SizedBox(height: SadafSpace.s2),
          Text(
            widget.exportMode
                ? 'گذرواژه‌ای جدا از رمز قفل برنامه انتخاب کنید؛ '
                      'دست‌کم ${toPersianDigits('$backupPassphraseMinLength')} '
                      'نویسه. بدون آن فایل پشتیبان باز نمی‌شود.'
                : 'گذرواژه‌ای را که هنگام ساختن این پشتیبان انتخاب '
                      'کردید وارد کنید.',
            style: sadafText(SadafType.sm, FontWeight.w400, SadafColor.ink2),
          ),
          const SizedBox(height: SadafSpace.s4),
          SadafField(
            label: widget.exportMode
                ? 'گذرواژه پشتیبان'
                : 'گذرواژه فایل پشتیبان',
            controller: _first,
            autofocus: true,
            obscure: _obscure,
            ltr: true,
            error: _error,
            textInputAction: widget.exportMode
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmitted: widget.exportMode ? null : (_) => _submit(),
            onChanged: (_) => setState(() => _error = null),
            suffix: IconButton(
              tooltip: _obscure ? 'نمایش گذرواژه' : 'پنهان کردن گذرواژه',
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
          if (widget.exportMode) ...[
            const SizedBox(height: SadafSpace.s2),
            _StrengthHint(strength: strength),
            const SizedBox(height: SadafSpace.s1),
            Text(
              'قدرت گذرواژه: ${strengthLabels[strength]}',
              style: sadafText(SadafType.cap, FontWeight.w600, SadafColor.ink2),
            ),
            const SizedBox(height: SadafSpace.s3),
            SadafField(
              label: 'تکرار گذرواژه پشتیبان',
              controller: _second,
              obscure: _obscure,
              ltr: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              onChanged: (_) => setState(() => _error = null),
            ),
          ],
          const SizedBox(height: SadafSpace.s4),
          SadafButton(
            label: widget.exportMode ? 'ادامه' : 'بررسی فایل',
            onTap: _submit,
          ),
        ],
      ),
    );
  }

  void _submit() {
    final passphrase = _first.text;
    if (widget.exportMode) {
      if (passphrase.length < backupPassphraseMinLength) {
        setState(
          () => _error =
              'گذرواژه باید دست‌کم '
              '${toPersianDigits('$backupPassphraseMinLength')} نویسه باشد',
        );
        return;
      }
      if (passphrase != _second.text) {
        setState(() => _error = 'دو گذرواژه یکسان نیستند');
        return;
      }
    } else if (passphrase.isEmpty) {
      setState(() => _error = 'گذرواژه را وارد کنید');
      return;
    }
    Navigator.of(context).pop(passphrase);
  }
}

class _StrengthHint extends StatelessWidget {
  const _StrengthHint({required this.strength});
  final int strength;

  @override
  Widget build(BuildContext context) {
    final colors = [
      SadafColor.neg,
      SadafColor.warn,
      SadafColor.accent,
      SadafColor.pos,
    ];
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i < strength ? colors[strength] : SadafColor.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (i < 2) const SizedBox(width: 6),
        ],
      ],
    );
  }
}
