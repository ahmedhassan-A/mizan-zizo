import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/backup_crypto.dart';
import 'package:mizan/src/data/backup_service.dart' show BackupFormatException;
import 'package:mizan/src/data/drive_backup.dart';

const _pw = 'كلمة-سر-قوية-1';

class _FakeAuth implements DriveAuthGateway {
  _FakeAuth({this.token = 'tok', this.interactiveToken});
  String? token;
  String? interactiveToken;
  int interactiveCalls = 0;

  @override
  Future<String?> existingToken() async => token;

  @override
  Future<String?> requestToken() async {
    interactiveCalls++;
    return interactiveToken ?? token;
  }
}

class _FakeFiles implements DriveFilesGateway {
  final files = <String, (String, List<int>, DateTime)>{};
  var seq = 0;
  bool failUpload = false;

  @override
  Future<List<DriveBackupInfo>> listBackups() async => [
        for (final e in files.entries)
          DriveBackupInfo(id: e.key, name: e.value.$1, createdAt: e.value.$3),
      ];

  @override
  Future<DriveBackupInfo> upload(String name, List<int> bytes) async {
    if (failUpload) throw StateError('network');
    final id = 'f${++seq}';
    final at = DateTime.utc(2026, 11, 23, 20, 0, seq);
    files[id] = (name, bytes, at);
    return DriveBackupInfo(id: id, name: name, createdAt: at, sizeBytes: bytes.length);
  }

  @override
  Future<List<int>> download(String id) async => files[id]!.$2;
}

DriveBackupService _svc(_FakeFiles files, _FakeAuth auth, {DateTime? now}) =>
    DriveBackupService(gatewayFor: (_) => files, auth: auth, now: () => now ?? DateTime(2026, 11, 23, 23, 45, 7));

void main() {
  test('الاسم بوقت الجهاز الحقيقي بالصيغة الثابتة، بلا تاريخ مفبرك', () {
    final s = _svc(_FakeFiles(), _FakeAuth(), now: DateTime(2026, 3, 4, 5, 6, 7));
    expect(s.backupName(), 'mizan-backup-20260304-050607.mzbk');
  });

  test('بلا حساب/إلغاء: فشل صادق ولا استدعاء شبكة', () async {
    final files = _FakeFiles();
    final auth = _FakeAuth(token: null, interactiveToken: null);
    final r = await _svc(files, auth).uploadBackup('{"v":3}', passphrase: _pw);
    expect(r.ok, isFalse);
    expect(r.message, contains('تسجيل دخول Google'));
    expect(files.files, isEmpty, reason: 'لا ملف أُنشئ بلا تخويل');
  });

  test('رفع ناجح: UTF-8 عربي سليم البايتات واسم بصيغة النسخة', () async {
    final files = _FakeFiles();
    final r = await _svc(files, _FakeAuth()).uploadBackup('{"ع":"ذهب"}', passphrase: _pw);
    expect(r.ok, isTrue);
    final stored = files.files.values.single;
    expect(stored.$1, 'mizan-backup-20261123-234507.mzbk');
    expect(isEncryptedBackupBytes(stored.$2), isTrue, reason: 'لا نص صريح على Drive');
    expect(utf8.decode(stored.$2, allowMalformed: true), isNot(contains('ذهب')));
    expect(await decryptBackupBytes(stored.$2, _pw), utf8.encode('{"ع":"ذهب"}'));
    expect(r.info!.sizeBytes, stored.$2.length);
  });

  test('فشل الرفع: رسالة صادقة، النسخة المحلية لا يُدَّعى فقدها', () async {
    final files = _FakeFiles()..failUpload = true;
    final r = await _svc(files, _FakeAuth()).uploadBackup('x', passphrase: _pw);
    expect(r.ok, isFalse);
    expect(r.message, contains('النسخة المحلية سليمة'));
  });

  test('لا حذف تلقائي إطلاقًا: كل النسخ تُحفَظ بعد رفعات متتالية', () async {
    final files = _FakeFiles();
    final svc = _svc(files, _FakeAuth());
    for (var i = 0; i < 7; i++) {
      final r = await svc.uploadBackup('v$i', passphrase: _pw);
      expect(r.ok, isTrue);
    }
    expect(files.files.length, 7,
        reason: 'سياسة الاحتفاظ/الحذف قرار محجوز للمالك؛ الافتراضي حفظ الكل');
    expect(files.files.keys.toSet(), {'f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7'});
  });

  test('القائمة بلا حساب: فاضية بصدق لا خطأ؛ ومع حساب: الأحدث أولًا', () async {
    final files = _FakeFiles();
    final svcAnon = _svc(files, _FakeAuth(token: null));
    expect(await svcAnon.listBackups(), isEmpty);

    final svc = _svc(files, _FakeAuth());
    await svc.uploadBackup('a', passphrase: _pw);
    await svc.uploadBackup('b', passphrase: _pw);
    final list = await svc.listBackups();
    expect(list.length, 2);
    expect(list.first.createdAt.isAfter(list.last.createdAt), isTrue);
  });

  test('التنزيل: بلا حساب يرمي صدقًا؛ ومعه يرجع البايتات كما رُفعت', () async {
    final files = _FakeFiles();
    expect(
      () => _svc(files, _FakeAuth(token: null)).downloadBackup('f1'),
      throwsA(predicate((e) => e is DriveBackupException && e.message.contains('تسجيل دخول'))),
    );
    final svc = _svc(files, _FakeAuth());
    final r = await svc.uploadBackup('{"أ":1}', passphrase: _pw);
    final bytes = await svc.downloadBackup(r.info!.id);
    expect(bytes, files.files[r.info!.id]!.$2, reason: 'البايتات كما رُفعت');
    expect(await svc.downloadBackupText(r.info!.id, passphrase: _pw), '{"أ":1}');
    await expectLater(svc.downloadBackupText(r.info!.id, passphrase: 'غلط-غلط-غلط-1'),
        throwsA(isA<BackupFormatException>()));
  });

  test('كلمة سر قصيرة: لا تشفير ولا تخويل ولا رفع', () async {
    final files = _FakeFiles();
    final auth = _FakeAuth();
    final r = await _svc(files, auth).uploadBackup('x', passphrase: 'قصير');
    expect(r.ok, isFalse);
    expect(files.files, isEmpty);
    expect(auth.interactiveCalls, 0);
  });

  test('مفتاح التشغيل مطفأ: لا كتابة سحابية قبل ثلاثية الأمان', () {
    expect(kDriveBackupEnabled, isFalse,
        reason: 'OAuth حقيقي + قرار تشفير الملف + سلامة استرجاع من Drive نفسه');
  });
}
