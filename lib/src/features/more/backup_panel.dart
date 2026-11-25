import 'dart:convert';
import '../../core/ui_lang.dart';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/alerts_providers.dart';
import '../../data/auth_state.dart';
import '../../data/backup_crypto.dart';
import '../../data/backup_service.dart';
import '../../data/drive_backup.dart';
import '../../data/portfolio_db.dart';
import '../../data/portfolio_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// خدمة Drive: null افتراضيًّا (غير مهيّأة في البناء). حتى لو وُجدت، الواجهة
/// لا تظهر إلا لو kDriveBackupEnabled صحيح — التفعيل قرار المالك.
final driveBackupServiceProvider = Provider<DriveBackupService?>((ref) => null);

const _kLastBackupKey = 'backup.lastFileAt';

/// آخر نسخة ملف أُنشئت على هذا الجهاز (تاريخ فقط، لا محتوى).
final lastBackupProvider = FutureProvider<DateTime?>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  final s = prefs.getString(_kLastBackupKey);
  return s == null ? null : DateTime.tryParse(s);
});

String _countsLine(Map<String, int> m) {
  final names = UiLang.english ? {'bags': 'pieces', 'goals': 'goals', 'sales': 'sales', 'alerts': 'alerts', 'zakatRecords': 'zakat records'} : {'bags': 'قطع', 'goals': 'أهداف', 'sales': 'عمليات بيع', 'alerts': 'تنبيهات', 'zakatRecords': 'سجلات زكاة'};  // l10n-ok: Arabic half of the table-name branch (English map on the same line)
  final parts = [for (final e in m.entries) if (e.value > 0) '${e.value} ${names[e.key]}'];
  return parts.isEmpty ? tr('لا شيء', 'nothing') : parts.join(tr('، ', ', '));
}


/// الحد الأدنى لعبارة سر النسخة: يمنع الأقصر من أن تكون نية طيبة بلا حماية فعلية.

/// عبارة سر جديدة بتأكيد: ترجع النص أو null عند الإلغاء. لا تُخزَّن ولا تُسجَّل.
class _NewPassphraseDialog extends StatefulWidget {
  const _NewPassphraseDialog();
  @override
  State<_NewPassphraseDialog> createState() => _NewPassphraseDialogState();
}

class _NewPassphraseDialogState extends State<_NewPassphraseDialog> {
  final _a = TextEditingController();
  final _b = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _submit() {
    if (_a.text.length < kMinBackupPassphraseLength) {
      setState(() => _err = tr('كلمة السر لازم تكون $kMinBackupPassphraseLength حروف أو أرقام على الأقل.', 'The password must be at least $kMinBackupPassphraseLength characters.'));
    } else if (_a.text != _b.text) {
      setState(() => _err = tr('الكلمتين مش متطابقتين.', 'The two passwords do not match.'));
    } else {
      Navigator.pop(context, _a.text);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('كلمة سر للنسخة', 'Backup password')),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr('اختار كلمة سر خاصة بالنسخة دي، وهتحتاجها نفسها وقت الاستعادة. لو نسيتها مفيش أي طريقة نفتح بيها النسخة، ومحدش يقدر يسترجعها ليك.',
                  'Choose a password just for this backup. You will need the same password when restoring. If you forget it there is no way to open the backup, and nobody can recover it for you.'),
            ),
            TextField(key: const Key('backupPass'), controller: _a, obscureText: true,
                decoration: InputDecoration(labelText: tr('كلمة السر', 'Password'))),
            TextField(key: const Key('backupPass2'), controller: _b, obscureText: true,
                decoration: InputDecoration(labelText: tr('أعد كتابتها', 'Retype it'))),
            if (_err != null)
              Padding(
                padding: const EdgeInsets.only(top: MizanSpacing.x2),
                child: Text(_err!, key: const Key('backupPassErr'), style: TextStyle(color: context.palette.down)),
              ),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('إلغاء', 'Cancel'))),
          TextButton(onPressed: _submit, child: Text(tr('شفّر ونزّل', 'Encrypt and download'))),
        ],
      );
}

/// عبارة سر لفتح ملف مشفّر. ترجع النص أو null عند الإلغاء.
class _AskPassphraseDialog extends StatefulWidget {
  const _AskPassphraseDialog({this.error});
  final String? error;
  @override
  State<_AskPassphraseDialog> createState() => _AskPassphraseDialogState();
}

class _AskPassphraseDialogState extends State<_AskPassphraseDialog> {
  final _a = TextEditingController();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('النسخة مشفّرة', 'The backup is encrypted')),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('اكتب كلمة السر اللي اخترتها وقت عمل النسخة.', 'Enter the password you chose when making the backup.')),
            TextField(key: const Key('restorePass'), controller: _a, obscureText: true,
                decoration: InputDecoration(labelText: tr('كلمة السر', 'Password'))),
            if (widget.error != null) Text(widget.error!),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('إلغاء', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(context, _a.text), child: Text(tr('افتح', 'Open'))),
        ],
      );
}

/// نسخة الملف المحمولة (12.6أ، القناة 1) والاستعادة منه بمعاينة واختيار دمج/استبدال.
/// حدود صادقة معروضة للمستخدم: الملف غير مشفر في هذا الإصدار، وDrive غير متاح بعد.
class BackupPanel extends ConsumerStatefulWidget {
  const BackupPanel({super.key, this.pickBytes, this.restoreRunner, this.driveEnabled = kDriveBackupEnabled});

  /// حقن للاختبار فقط؛ الافتراضي هو مفتاح البناء.
  final bool driveEnabled;

  /// حقن للاختبار: بدل منتقي الملفات الحقيقي.
  final Future<List<int>?> Function()? pickBytes;

  /// حقن للاختبار: بدل التطبيق الحقيقي، لاختبار رسالة كل نتيجة.
  final RestoreResult Function(PortfolioDb, BackupSnapshot, RestoreMode)? restoreRunner;

  @override
  ConsumerState<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends ConsumerState<BackupPanel> {
  bool _busy = false;
  String? _message;
  bool _isError = false;

  void _say(String m, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = m;
      _isError = error;
    });
  }

  Future<void> _backup({bool toDrive = false}) async {
    final pass = await showDialog<String>(context: context, builder: (_) => const _NewPassphraseDialog());
    if (pass == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final pf = await ref.read(portfolioDbProvider.future);
      final now = DateTime.now();
      final text = encodeBackup(readSnapshot(pf), now: now);
      if (toDrive) {
        final svc = ref.read(driveBackupServiceProvider);
        if (svc == null) {
          _say(tr('النسخ على Drive مش متاح في البناء ده.', 'Drive backups are not available in this build.'), error: true);
          return;
        }
        final r = await svc.uploadBackup(text, passphrase: pass);
        _say(r.message, error: !r.ok);
        return;
      }
      final encrypted = await encryptBackupBytes(utf8.encode(text), pass);
      final d = now.toUtc();
      final name =
          'mizan-backup-${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}.mzbk';
      await SharePlus.instance.share(
        ShareParams(files: [XFile.fromData(Uint8List.fromList(encrypted), mimeType: 'application/octet-stream', name: name)]),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLastBackupKey, now.toUtc().toIso8601String());
      ref.invalidate(lastBackupProvider);
      _say(tr('النسخة المشفّرة جاهزة. احتفظ بالملف وبكلمة السر، من غيرها مش هتتفتح.', 'The encrypted backup is ready. Keep the file and the password; it cannot be opened without them.'));
    } on BackupFormatException catch (e) {
      _say(tr(e.message, e.en ?? e.message), error: true);
    } catch (_) {
      _say(tr('النسخة ماتعملتش. جرّب تاني.', 'The backup wasn\'t made. Try again.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore({bool fromDrive = false}) async {
    setState(() => _busy = true);
    try {
      final List<int> bytes;
      if (fromDrive) {
        final svc = ref.read(driveBackupServiceProvider);
        if (svc == null) {
          _say(tr('الاستعادة من Drive مش متاحة في البناء ده.', 'Restoring from Drive is not available in this build.'), error: true);
          return;
        }
        final all = await svc.listBackups();
        if (all.isEmpty) {
          _say(tr('مفيش نسخ على Drive للحساب ده.', 'There are no Drive backups for this account.'));
          return;
        }
        bytes = await svc.downloadBackup(all.first.id);
      } else if (widget.pickBytes != null) {
        final b = await widget.pickBytes!();
        if (b == null) return;
        bytes = b;
      } else {
        final picked = await FilePicker.pickFile(type: FileType.any);
        if (picked == null) return;
        bytes = await picked.readAsBytes();
      }
      final BackupFile file;
      try {
        String? pass;
        if (isEncryptedBackupBytes(bytes)) {
          if (!mounted) return;
          pass = await showDialog<String>(context: context, builder: (_) => const _AskPassphraseDialog());
          if (pass == null) return;
        }
        file = decodeBackup(await backupTextFromPickedBytes(bytes, passphrase: pass));
      } on BackupFormatException catch (e) {
        // نصوص رفض الملف ثنائية اللغة عند رميها؛ في الإنجليزية نؤكد أيضًا أن شيئًا لم يُستعد.
        _say(
          UiLang.english ? '${e.message} Nothing was restored.' : e.message,
          error: true,
        );
        return;
      } on FormatException {
        _say(tr('الملف ده مش نسخة احتياطية من ميزان.', 'This file is not a Mizan backup.'), error: true);
        return;
      }
      final pf = await ref.read(portfolioDbProvider.future);
      final preview = previewRestore(readSnapshot(pf), file.snapshot);
      if (!mounted) return;
      final mode = await showDialog<RestoreMode>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('استعادة من ملف', 'Restore from file')),
          content: Text(
            tr(
                'هيضاف: ${_countsLine(preview.added)}\n'  // l10n-ok: inside a multi-line tr-call; English twin follows
                'موجود ومطابق: ${_countsLine(preview.same)}\n'  // l10n-ok: inside a multi-line tr-call; English twin follows
                'موجود بقيمة مختلفة: ${_countsLine(preview.conflicts)}\n\n'  // l10n-ok: inside a multi-line tr-call; English twin follows
                'دمج: بيضيف الناقص بس وبيسيب اللي عندك.\n'  // l10n-ok: inside a multi-line tr-call; English twin follows
                'استبدال: بيخلي بياناتك زي الملف بالظبط، وهيتمسح عندك: ${_countsLine(preview.removedOnReplace)}.',  // l10n-ok: inside a multi-line tr-call; English twin follows
                'Will be added: ${_countsLine(preview.added)}\n'
                'Already present and identical: ${_countsLine(preview.same)}\n'
                'Present with a different value: ${_countsLine(preview.conflicts)}\n\n'
                'Merge: adds only what is missing and keeps what you have.\n'
                'Replace: makes your data exactly like the file, and this will be deleted from your data: ${_countsLine(preview.removedOnReplace)}.'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء', 'Cancel'))),
            TextButton(onPressed: () => Navigator.pop(ctx, RestoreMode.merge), child: Text(tr('دمج', 'Merge'))),
            TextButton(onPressed: () => Navigator.pop(ctx, RestoreMode.replace), child: Text(tr('استبدال', 'Replace'))),
          ],
        ),
      );
      if (mode == null) return;
      final result = (widget.restoreRunner ?? tryApplyRestore)(pf, file.snapshot, mode);
      if (result == RestoreResult.applied) {
        ref.invalidate(bagsProvider);
        ref.invalidate(goalsProvider);
        ref.invalidate(salesProvider);
        ref.invalidate(alertRulesProvider);
        _say(mode == RestoreMode.merge ? tr('تم الدمج.', 'Merged.') : tr('تم الاستبدال.', 'Replaced.'));
      } else if (result == RestoreResult.rolledBack) {
        _say(tr('الاستعادة ماكملتش، وبياناتك زي ما كانت بالظبط. جرّب تاني.', 'The restore didn\'t complete, and your data is exactly as it was. Try again.'), error: true);
      } else {
        // لا نعرف الحالة: نحدّث العرض من القاعدة ونطلب المراجعة قبل أي محاولة جديدة.
        ref.invalidate(bagsProvider);
        ref.invalidate(goalsProvider);
        ref.invalidate(salesProvider);
        ref.invalidate(alertRulesProvider);
        _say(tr('الاستعادة وقفت ومش قادرين نتأكد من حالة بياناتك. راجع محفظتك وأهدافك وتنبيهاتك قبل ما تحاول تاني.', 'The restore stopped and we can\'t confirm the state of your data. Check your wallet, goals and alerts before trying again.'),
            error: true);
      }
    } catch (_) {
      _say(tr('الاستعادة ماكملتش. جرّب تاني.', 'The restore didn\'t complete. Try again.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final auth = ref.watch(authProvider);
    final last = ref.watch(lastBackupProvider).asData?.value;
    final enabled = !auth.isGuest && !_busy;
    final lastText = last == null
        ? tr('لسه مفيش نسخة على الجهاز ده.', 'No backup on this device yet.')
        : '${tr('آخر نسخة', 'Last backup')}: ${last.toLocal().year}/${last.toLocal().month.toString().padLeft(2, '0')}/${last.toLocal().day.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: Icon(Icons.save_alt, color: p.gold, size: 20),
          title: Text(tr('نزّل نسخة احتياطية', 'Download a backup'), style: TextStyle(color: enabled ? p.text : p.faint)),
          subtitle: Text(auth.isGuest ? tr('سجّل دخولك الأول عشان في بيانات تنسخها.', 'Sign in first so there is data to back up.') : lastText,
              style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          onTap: enabled ? _backup : null,
        ),
        ListTile(
          leading: Icon(Icons.restore, color: p.gold, size: 20),
          title: Text(tr('استعادة من ملف', 'Restore from file'), style: TextStyle(color: enabled ? p.text : p.faint)),
          onTap: enabled ? _restore : null,
        ),
        if (widget.driveEnabled && ref.watch(driveBackupServiceProvider) != null) ...[
          ListTile(
            key: const Key('drive-backup'),
            leading: Icon(Icons.cloud_upload_outlined, color: p.gold, size: 20),
            title: Text(tr('انسخ على Drive (مشفّرة)', 'Back up to Drive (encrypted)'), style: TextStyle(color: enabled ? p.text : p.faint)),
            onTap: enabled ? () => _backup(toDrive: true) : null,
          ),
          ListTile(
            key: const Key('drive-restore'),
            leading: Icon(Icons.cloud_download_outlined, color: p.gold, size: 20),
            title: Text(tr('استعد آخر نسخة من Drive', 'Restore the latest Drive backup'), style: TextStyle(color: enabled ? p.text : p.faint)),
            onTap: enabled ? () => _restore(fromDrive: true) : null,
          ),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x4, vertical: MizanSpacing.x2),
          child: Text(
            tr('النسخة بتتشفّر بكلمة سر انت بتختارها، ولازم تدخلها نفسها وقت الاستعادة. لو نسيتها النسخة مش هتتفتح. النسخ على Drive لسه مش متاحة.', 'The backup is encrypted with a password you choose, and you must enter the same password when restoring. If you forget it the backup cannot be opened. Drive backups are not available yet.'),
            style: TextStyle(color: p.faint, fontSize: MizanType.s12),
          ),
        ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x4),
            child: Text(_message!, style: TextStyle(color: _isError ? p.down : p.text, fontSize: MizanType.s12)),
          ),
      ],
    );
  }
}
