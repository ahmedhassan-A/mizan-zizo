import 'dart:convert';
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
  const names = {'bags': 'قطع', 'goals': 'أهداف', 'sales': 'عمليات بيع', 'alerts': 'تنبيهات', 'zakatRecords': 'سجلات زكاة'};
  final parts = [for (final e in m.entries) if (e.value > 0) '${e.value} ${names[e.key]}'];
  return parts.isEmpty ? 'لا شيء' : parts.join('، ');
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
      setState(() => _err = 'كلمة السر لازم تكون $kMinBackupPassphraseLength حروف أو أرقام على الأقل.');
    } else if (_a.text != _b.text) {
      setState(() => _err = 'الكلمتين مش متطابقتين.');
    } else {
      Navigator.pop(context, _a.text);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('كلمة سر للنسخة'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'اختار كلمة سر خاصة بالنسخة دي، وهتحتاجها نفسها وقت الاستعادة. '
              'لو نسيتها مفيش أي طريقة نفتح بيها النسخة، ومحدش يقدر يسترجعها ليك.',
            ),
            TextField(key: const Key('backupPass'), controller: _a, obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة السر')),
            TextField(key: const Key('backupPass2'), controller: _b, obscureText: true,
                decoration: const InputDecoration(labelText: 'أعد كتابتها')),
            if (_err != null)
              Padding(
                padding: const EdgeInsets.only(top: MizanSpacing.x2),
                child: Text(_err!, key: const Key('backupPassErr'), style: TextStyle(color: context.palette.down)),
              ),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(onPressed: _submit, child: const Text('شفّر ونزّل')),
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
        title: const Text('النسخة مشفّرة'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('اكتب كلمة السر اللي اخترتها وقت عمل النسخة.'),
            TextField(key: const Key('restorePass'), controller: _a, obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة السر')),
            if (widget.error != null) Text(widget.error!),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(context, _a.text), child: const Text('افتح')),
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
          _say('النسخ على Drive مش متاح في البناء ده.', error: true);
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
      _say('النسخة المشفّرة جاهزة. احتفظ بالملف وبكلمة السر، من غيرها مش هتتفتح.');
    } catch (_) {
      _say('النسخة ماتعملتش. جرّب تاني.', error: true);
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
          _say('الاستعادة من Drive مش متاحة في البناء ده.', error: true);
          return;
        }
        final all = await svc.listBackups();
        if (all.isEmpty) {
          _say('مفيش نسخ على Drive للحساب ده.');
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
        _say(e.message, error: true);
        return;
      } on FormatException {
        _say('الملف ده مش نسخة احتياطية من ميزان.', error: true);
        return;
      }
      final pf = await ref.read(portfolioDbProvider.future);
      final preview = previewRestore(readSnapshot(pf), file.snapshot);
      if (!mounted) return;
      final mode = await showDialog<RestoreMode>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('استعادة من ملف'),
          content: Text(
            'هيضاف: ${_countsLine(preview.added)}\n'
            'موجود ومطابق: ${_countsLine(preview.same)}\n'
            'موجود بقيمة مختلفة: ${_countsLine(preview.conflicts)}\n\n'
            'دمج: بيضيف الناقص بس وبيسيب اللي عندك.\n'
            'استبدال: بيخلي بياناتك زي الملف بالظبط، وهيتمسح عندك: ${_countsLine(preview.removedOnReplace)}.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(ctx, RestoreMode.merge), child: const Text('دمج')),
            TextButton(onPressed: () => Navigator.pop(ctx, RestoreMode.replace), child: const Text('استبدال')),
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
        _say(mode == RestoreMode.merge ? 'تم الدمج.' : 'تم الاستبدال.');
      } else if (result == RestoreResult.rolledBack) {
        _say('الاستعادة ماكملتش، وبياناتك زي ما كانت بالظبط. جرّب تاني.', error: true);
      } else {
        // لا نعرف الحالة: نحدّث العرض من القاعدة ونطلب المراجعة قبل أي محاولة جديدة.
        ref.invalidate(bagsProvider);
        ref.invalidate(goalsProvider);
        ref.invalidate(salesProvider);
        ref.invalidate(alertRulesProvider);
        _say('الاستعادة وقفت ومش قادرين نتأكد من حالة بياناتك. راجع محفظتك وأهدافك وتنبيهاتك قبل ما تحاول تاني.',
            error: true);
      }
    } catch (_) {
      _say('الاستعادة ماكملتش. جرّب تاني.', error: true);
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
        ? 'لسه مفيش نسخة على الجهاز ده.'
        : 'آخر نسخة: ${last.toLocal().year}/${last.toLocal().month.toString().padLeft(2, '0')}/${last.toLocal().day.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: Icon(Icons.save_alt, color: p.gold, size: 20),
          title: Text('نزّل نسخة احتياطية', style: TextStyle(color: enabled ? p.text : p.faint)),
          subtitle: Text(auth.isGuest ? 'سجّل دخولك الأول عشان في بيانات تنسخها.' : lastText,
              style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          onTap: enabled ? _backup : null,
        ),
        ListTile(
          leading: Icon(Icons.restore, color: p.gold, size: 20),
          title: Text('استعادة من ملف', style: TextStyle(color: enabled ? p.text : p.faint)),
          onTap: enabled ? _restore : null,
        ),
        if (widget.driveEnabled && ref.watch(driveBackupServiceProvider) != null) ...[
          ListTile(
            key: const Key('drive-backup'),
            leading: Icon(Icons.cloud_upload_outlined, color: p.gold, size: 20),
            title: Text('انسخ على Drive (مشفّرة)', style: TextStyle(color: enabled ? p.text : p.faint)),
            onTap: enabled ? () => _backup(toDrive: true) : null,
          ),
          ListTile(
            key: const Key('drive-restore'),
            leading: Icon(Icons.cloud_download_outlined, color: p.gold, size: 20),
            title: Text('استعد آخر نسخة من Drive', style: TextStyle(color: enabled ? p.text : p.faint)),
            onTap: enabled ? () => _restore(fromDrive: true) : null,
          ),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x4, vertical: MizanSpacing.x2),
          child: Text(
            'النسخة بتتشفّر بكلمة سر انت بتختارها، ولازم تدخلها نفسها وقت الاستعادة. لو نسيتها النسخة مش هتتفتح. النسخ على Drive لسه مش متاحة.',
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
