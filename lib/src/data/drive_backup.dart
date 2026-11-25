import 'dart:async';
import '../core/ui_lang.dart';
import 'dart:convert';

import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;

import '../core/clock.dart';
import 'backup_crypto.dart';

/// مفتاح تشغيل ميزة النسخ على Drive. يبقى false حتى تكتمل ثلاثتها معًا:
/// (1) تهيئة OAuth الحقيقية في Google Cloud (وضع Testing خاص)، (2) التشفير: مربوط بكلمة سر المستخدم (اعتماد المالك 24 نوفمبر 16:11) في الخدمة،
/// (3) سلامة الاسترجاع مثبتة على الملف النازل من Drive نفسه لا ملف محلي فقط.
/// لا كتابة سحابية حقيقية طالما هو false — لا واجهة تفعيل ولا استدعاء.
const kDriveBackupEnabled = false;

/// نطاق مجلد بيانات التطبيق المخفي: لا تظهر الملفات في واجهة Drive ولا تُشارك
/// ولا تُنقل — أقل كشف ممكن لنسخة تحمل بيانات مالية شخصية.
const kDriveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';

class DriveBackupException implements Exception {
  const DriveBackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// ملخص نسخة موجودة على Drive.
class DriveBackupInfo {
  const DriveBackupInfo({required this.id, required this.name, required this.createdAt, this.sizeBytes});
  final String id;
  final String name;
  final DateTime createdAt;
  final int? sizeBytes;
}

/// واجهة ملفات Drive الضيقة — التنفيذ الحقيقي Google Drive API v3، والاختبارات
/// تزوّفها. لا منطق هنا: قواعد التسمية والأخطاء في الخدمة فوقها.
///
/// عمدًا لا توجد عملية حذف هنا: المجلد المخفي لا يدعم السلة، فأي حذف نهائي
/// لا رجعة فيه، وسياسة الاحتفاظ/التنظيف قرار محجوز للمالك لم يُعتمد بعد.
/// الافتراضي المعتمد: كل النسخ تُحفَظ ولا يُحذف منها شيء تلقائيًّا.
abstract class DriveFilesGateway {
  Future<List<DriveBackupInfo>> listBackups();
  Future<DriveBackupInfo> upload(String name, List<int> bytes);
  Future<List<int>> download(String id);
}

/// بوابة مصادقة Google الضيقة: ترجع توكن وصول للنطاق أو null بلا حساب/رفض.
abstract class DriveAuthGateway {
  /// توكن حالي بلا واجهة (تخويل سابق)، أو null.
  Future<String?> existingToken();
  /// يطلب التخويل بواجهة Google؛ null لو ألغى المستخدم.
  Future<String?> requestToken();
}

/// نتيجة عملية بنص صادق للواجهة.
class DriveBackupResult {
  const DriveBackupResult({required this.ok, required this.message, this.info});
  final bool ok;
  final String message;
  final DriveBackupInfo? info;
}

/// نسخ ميزان الاحتياطي على مجلد بيانات التطبيق المخفي في Drive (اعتماد المالك
/// 22 نوفمبر 00:53: نسخ على الحساب + الهاتف + خيار Drive — بلا أي اعتماد
/// لحذف أو سياسة احتفاظ، فكل النسخ تُحفَظ كما هي).
/// لا يعمل فعليًّا طالما kDriveBackupEnabled = false — راجع ثلاثية التشغيل فوقه.
class DriveBackupService {
  DriveBackupService({
    required DriveFilesGateway Function(String accessToken) gatewayFor,
    required DriveAuthGateway auth,
    DateTime Function()? now,
  })  : _now = now ?? mizanNow {
    _gatewayFor = gatewayFor;
    _auth = auth;
  }

  late final DriveFilesGateway Function(String accessToken) _gatewayFor;
  late final DriveAuthGateway _auth;
  final DateTime Function() _now;

  String _two(int v) => v.toString().padLeft(2, '0');

  /// اسم النسخة بوقت الجهاز الحقيقي — لا تاريخ مفبرك.
  String backupName() {
    final n = _now();
    return 'mizan-backup-${n.year}${_two(n.month)}${_two(n.day)}-${_two(n.hour)}${_two(n.minute)}${_two(n.second)}.mzbk';
  }

  /// يشفّر نص النسخة بكلمة سر المستخدم ثم يرفعها كملف جديد. لا يُرفع نص صريح
  /// أبدًا: بلا كلمة سر صالحة لا يحدث رفع ولا اتصال شبكة. لا حذف ولا تنظيف
  /// تلقائي: النسخ القديمة تبقى كما هي حتى يقرر المالك سياسة احتفاظ صراحةً.
  Future<DriveBackupResult> uploadBackup(String backupText, {required String passphrase}) async {
    if (passphrase.length < kMinBackupPassphraseLength) {
      return DriveBackupResult(ok: false, message: tr('كلمة السر لازم تكون $kMinBackupPassphraseLength حروف أو أرقام على الأقل.', 'The password must be at least $kMinBackupPassphraseLength characters.'));
    }
    final List<int> encrypted;
    try {
      encrypted = await encryptBackupBytes(utf8.encode(backupText), passphrase);
    } catch (_) {
      return DriveBackupResult(ok: false, message: tr('التشفير مكملش، ومفيش حاجة اترفعت.', 'Encryption did not finish and nothing was uploaded.'));
    }
    final token = await _auth.requestToken();
    if (token == null) {
      return DriveBackupResult(
          ok: false, message: tr('النسخ على Drive محتاج تسجيل دخول Google والموافقة على الإذن.', 'Backing up to Drive needs a Google sign-in and your permission.'));
    }
    final g = _gatewayFor(token);
    try {
      final created = await g.upload(backupName(), encrypted);
      return DriveBackupResult(ok: true, message: tr('اترفعت نسخة مشفّرة على Drive باسم ${created.name}', 'An encrypted backup was uploaded to Drive as ${created.name}'), info: created);
    } catch (_) {
      return DriveBackupResult(ok: false, message: tr('الرفع على Drive مكملش. النسخة المحلية سليمة، حاول تاني.', 'The Drive upload did not finish. Your local data is safe, try again.'));
    }
  }

  /// كل النسخ على Drive، الأحدث أولًا. بلا حساب: قائمة فاضية بصدق لا خطأ.
  Future<List<DriveBackupInfo>> listBackups() async {
    final token = await _auth.existingToken();
    if (token == null) return const [];
    final all = await _gatewayFor(token).listBackups();
    all.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return all;
  }

  /// ينزّل نص نسخة للاسترجاع؛ الاسترجاع نفسه عبر decodeBackup الموجودة (كل شيء أو لا شيء).
  Future<List<int>> downloadBackup(String id) async {
    final token = await _auth.existingToken();
    if (token == null) {
      throw DriveBackupException(tr('الاسترجاع من Drive محتاج تسجيل دخول Google أولًا.', 'Restoring from Drive needs a Google sign-in first.'));
    }
    return _gatewayFor(token).download(id);
  }

  /// ينزّل نسخة ويفك تشفيرها بكلمة السر. كلمة غلط أو ملف تالف يرمي
  /// [BackupFormatException] ولا يُرجع نصًّا جزئيًّا؛ النص يمر بعدها على
  /// decodeBackup (كل شيء أو لا شيء). نسخة Drive القديمة غير المشفرة لا تُقبل
  /// بلا كلمة سر لأن الرفع لا ينتجها.
  Future<String> downloadBackupText(String id, {required String passphrase}) async {
    final bytes = await downloadBackup(id);
    return backupTextFromPickedBytes(bytes, passphrase: passphrase);
  }
}

/// عميل HTTP يضيف توكن الوصول — الحد الأدنى بلا اعتمادية إضافية.
class GoogleAuthClient extends http.BaseClient {
  GoogleAuthClient(this._token, [http.Client? inner]) : _inner = inner ?? http.Client();
  final String _token;
  final http.Client _inner;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers['Authorization'] = 'Bearer $_token';
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// التنفيذ الحقيقي فوق Drive API v3. قشرة شبكة رقيقة: لا منطق تسمية هنا،
/// ولا حذف إطلاقًا (راجع DriveFilesGateway).
class GoogleDriveFilesGateway implements DriveFilesGateway {
  GoogleDriveFilesGateway(String accessToken) : _api = drive.DriveApi(GoogleAuthClient(accessToken));
  final drive.DriveApi _api;

  static const _spaces = 'appDataFolder';
  static const _prefix = 'mizan-backup-';

  @override
  Future<List<DriveBackupInfo>> listBackups() async {
    final res = await _api.files.list(
      spaces: _spaces,
      q: "name contains '$_prefix' and trashed = false",
      orderBy: 'createdTime desc',
      $fields: 'files(id,name,createdTime,size)',
    );
    return [
      for (final f in res.files ?? const <drive.File>[])
        if (f.id != null && f.name != null && f.createdTime != null)
          DriveBackupInfo(
            id: f.id!,
            name: f.name!,
            createdAt: f.createdTime!,
            sizeBytes: f.size == null ? null : int.tryParse(f.size!.toString()),
          ),
    ];
  }

  @override
  Future<DriveBackupInfo> upload(String name, List<int> bytes) async {
    final meta = drive.File()
      ..name = name
      ..parents = [_spaces]
      ..mimeType = 'application/octet-stream';
    final media = drive.Media(Stream.value(bytes), bytes.length);
    final f = await _api.files.create(meta, uploadMedia: media, $fields: 'id,name,createdTime,size');
    return DriveBackupInfo(
      id: f.id!,
      name: f.name ?? name,
      createdAt: f.createdTime ?? mizanNow().toUtc(),
      sizeBytes: int.tryParse((f.size ?? bytes.length).toString()),
    );
  }

  @override
  Future<List<int>> download(String id) async {
    final media = await _api.files.get(id, downloadOptions: drive.DownloadOptions.fullMedia) as drive.Media;
    final out = <int>[];
    await for (final chunk in media.stream) {
      out.addAll(chunk);
    }
    return out;
  }
}
