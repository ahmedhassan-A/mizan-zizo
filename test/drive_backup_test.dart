import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/drive_backup.dart';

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
  final deleted = <String>[];
  var seq = 0;
  bool failUpload = false;
  final failDeleteIds = <String>{};
  bool failList = false;

  @override
  Future<List<DriveBackupInfo>> listBackups() async {
    if (failList) throw StateError('network');
    return [
      for (final e in files.entries)
        DriveBackupInfo(id: e.key, name: e.value.$1, createdAt: e.value.$3),
    ];
  }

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

  @override
  Future<void> deletePermanently(String id) async {
    if (failDeleteIds.contains(id)) throw StateError('network');
    deleted.add(id);
    files.remove(id);
  }
}

DriveBackupService _svc(_FakeFiles files, _FakeAuth auth, {DateTime? now}) =>
    DriveBackupService(gatewayFor: (_) => files, auth: auth, now: () => now ?? DateTime(2026, 11, 23, 23, 45, 7));

void main() {
  test('الاسم بوقت الجهاز الحقيقي بالصيغة الثابتة، بلا تاريخ مفبرك', () {
    final s = _svc(_FakeFiles(), _FakeAuth(), now: DateTime(2026, 3, 4, 5, 6, 7));
    expect(s.backupName(), 'mizan-backup-20260304-050607.json');
  });

  test('بلا حساب/إلغاء: فشل صادق ولا استدعاء شبكة', () async {
    final files = _FakeFiles();
    final auth = _FakeAuth(token: null, interactiveToken: null);
    final r = await _svc(files, auth).uploadBackup('{"v":3}');
    expect(r.ok, isFalse);
    expect(r.message, contains('تسجيل دخول Google'));
    expect(files.files, isEmpty, reason: 'لا ملف أُنشئ بلا تخويل');
  });

  test('رفع ناجح: UTF-8 عربي سليم البايتات واسم بصيغة النسخة', () async {
    final files = _FakeFiles();
    final r = await _svc(files, _FakeAuth()).uploadBackup('{"ع":"ذهب"}');
    expect(r.ok, isTrue);
    final stored = files.files.values.single;
    expect(stored.$1, 'mizan-backup-20261123-234507.json');
    expect(utf8.decode(stored.$2), '{"ع":"ذهب"}', reason: 'العربي يُرفع UTF-8 لا UTF-16');
    expect(r.info!.sizeBytes, stored.$2.length);
  });

  test('فشل الرفع: رسالة صادقة، النسخة المحلية لا يُدَّعى فقدها', () async {
    final files = _FakeFiles()..failUpload = true;
    final r = await _svc(files, _FakeAuth()).uploadBackup('x');
    expect(r.ok, isFalse);
    expect(r.message, contains('النسخة المحلية سليمة'));
  });

  test('الاحتفاظ: يبقي الأحدث 5 ويحذف الأقدم نهائيًّا بعد الرفع', () async {
    final files = _FakeFiles();
    final svc = _svc(files, _FakeAuth());
    for (var i = 0; i < 7; i++) {
      await svc.uploadBackup('v$i');
    }
    expect(files.files.length, 5);
    expect(files.deleted, ['f1', 'f2'], reason: 'الأقدم حُذف نهائيًّا (لا سلة في المجلد المخفي)');
    expect(files.files.keys.toSet(), {'f3', 'f4', 'f5', 'f6', 'f7'});
  });

  test('فشل حذف قديم لا يُسكَت: يُبلَّغ في الرسالة والرفع ناجح', () async {
    final files = _FakeFiles();
    final svc = _svc(files, _FakeAuth());
    for (var i = 0; i < 6; i++) {
      await svc.uploadBackup('v$i');
    }
    // بعد الرفع السادس حُذف f1 (خارج الخمسة). نجعل حذف f2 يفشل ثم نرفع نسخة سابعة.
    expect(files.deleted, ['f1']);
    files.failDeleteIds.add('f2');
    final r = await svc.uploadBackup('v7');
    expect(r.ok, isTrue);
    expect(r.message, contains('مقدرناش نحذف'));
    expect(files.files.containsKey('f2'), isTrue, reason: 'الفاشل حذفه بقي ولم يُدَّعَ حذفه');
  });

  test('فشل مراجعة القديم للتنظيف: يُبلَّغ صراحة', () async {
    final files = _FakeFiles();
    final svc = _svc(files, _FakeAuth());
    await svc.uploadBackup('v1');
    files.failList = true;
    final r = await svc.uploadBackup('v2');
    expect(r.ok, isTrue);
    expect(r.message, contains('مقدرناش نراجع النسخ القديمة'));
  });

  test('القائمة بلا حساب: فاضية بصدق لا خطأ؛ ومع حساب: الأحدث أولًا', () async {
    final files = _FakeFiles();
    final svcAnon = _svc(files, _FakeAuth(token: null));
    expect(await svcAnon.listBackups(), isEmpty);

    final svc = _svc(files, _FakeAuth());
    await svc.uploadBackup('a');
    await svc.uploadBackup('b');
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
    final r = await svc.uploadBackup('{"أ":1}');
    final bytes = await svc.downloadBackup(r.info!.id);
    expect(utf8.decode(bytes), '{"أ":1}');
  });

  test('مفتاح التشغيل مطفأ: لا كتابة سحابية قبل ثلاثية الأمان', () {
    expect(kDriveBackupEnabled, isFalse,
        reason: 'OAuth حقيقي + قرار تشفير الملف + سلامة استرجاع من Drive نفسه');
  });
}
