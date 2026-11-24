import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/drive_backup.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';

class _FakeAuth implements DriveAuthGateway {
  _FakeAuth({this.token = 'tok'});
  String? token;
  @override
  Future<String?> existingToken() async => token;
  @override
  Future<String?> requestToken() async => token;
}

class _FakeFiles implements DriveFilesGateway {
  final files = <String, (String, List<int>, DateTime)>{};
  var seq = 0;
  @override
  Future<List<DriveBackupInfo>> listBackups() async => [
        for (final e in files.entries)
          DriveBackupInfo(id: e.key, name: e.value.$1, createdAt: e.value.$3),
      ];
  @override
  Future<DriveBackupInfo> upload(String name, List<int> bytes) async {
    final id = 'f${++seq}';
    final at = DateTime.utc(2026, 11, 24, 8, 0, seq);
    files[id] = (name, bytes, at);
    return DriveBackupInfo(id: id, name: name, createdAt: at, sizeBytes: bytes.length);
  }
  @override
  Future<List<int>> download(String id) async => files[id]!.$2;
}

/// تكامل القناة السحابية: ما يُسترجع هو الملف النازل من بوابة Drive نفسه
/// (بايتات upload ثم download عبر DriveBackupService) لا نص محلي باليد —
/// ثم decodeBackup الحقيقية واستبدال كل شيء أو لا شيء على قاعدة فارغة.
void main() {
  late PortfolioDb pf;
  late AlertsDb al;
  final now = DateTime.utc(2026, 11, 24, 9);

  setUp(() {
    pf = PortfolioDb.openAt(':memory:');
    al = AlertsDb.sharingConnection(pf.connection);
  });
  tearDown(() => pf.close());

  void seed() {
    pf.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3500.25'),
      makingPaidEgp: Decimal.parse('120'),
      boughtAt: DateTime.utc(2026, 5, 1),
      note: 'هدية',
    ));
    pf.upsert(Bag(
      id: 'b2',
      assetCode: 'SILVER_999',
      weightGrams: Decimal.parse('10.5'),
      paidEgpPerGram: Decimal.parse('51.75'),
      makingPaidEgp: Decimal.zero,
      boughtAt: DateTime.utc(2026, 6, 2),
      note: "",
    ));
    pf.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('200'), name: 'جهاز'));
    pf.applySale(
      Sale(
        id: 's1',
        bagId: 'b1',
        assetCode: 'GOLD_21',
        soldGrams: Decimal.parse('20'),
        grossEgp: Decimal.parse('72000'),
        feesEgp: Decimal.zero,
        costBasisEgp: Decimal.parse('70005'),
        realizedProfitEgp: Decimal.parse('1995'),
        soldAt: DateTime.utc(2026, 9, 1),
      ),
      remainingGrams: Decimal.parse('30'),
    );
    al.upsertRule(AlertRule(
      id: 'a1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('3000'),
    ));
  }

  test('رفع عبر الخدمة ثم تنزيل من البوابة ثم decodeBackup+استبدال يعيد كل شيء حرفيًّا', () async {
    seed();
    final text = encodeBackup(readSnapshot(pf), now: now);
    final files = _FakeFiles();
    final svc = DriveBackupService(gatewayFor: (_) => files, auth: _FakeAuth(), now: () => now);

    final up = await svc.uploadBackup(text, passphrase: 'كلمة-سر-قوية-1');
    expect(up.ok, isTrue);
    expect((await svc.listBackups()).single.id, up.info!.id,
        reason: 'النسخة المرفوعة ظاهرة في القائمة — لا رفع صامت');

    // البايتات النازلة من البوابة هي مدخل الاسترجاع، لا النص المحلي.
    final downloaded = await svc.downloadBackupText(up.info!.id, passphrase: 'كلمة-سر-قوية-1');
    expect(downloaded, text, reason: 'دورة البايتات المشفّرة عبر البوابة سليمة');

    final file = decodeBackup(downloaded);
    final pf2 = PortfolioDb.openAt(':memory:');
    try {
      applyRestore(pf2, file.snapshot, RestoreMode.replace);
      expect(jsonDecode(encodeBackup(readSnapshot(pf2), now: now))['checksum'],
          jsonDecode(text)['checksum'],
          reason: 'الاسترجاع من ملف Drive النازل يعيد البصمة نفسها — كل شيء حرفيًّا');
    } finally {
      pf2.close();
    }
  });

  test('ملف نازل تالف عرضيًّا: decodeBackup ترفض ولا يُطبَّق شيء (كل شيء أو لا شيء)', () async {
    seed();
    final text = encodeBackup(readSnapshot(pf), now: now);
    final files = _FakeFiles();
    final svc = DriveBackupService(gatewayFor: (_) => files, auth: _FakeAuth(), now: () => now);
    final up = await svc.uploadBackup(text, passphrase: 'كلمة-سر-قوية-1');
    expect(up.ok, isTrue);

    // تلف عرضي: اقتطاع نهاية الملف المخزَّن كأن التنزيل انقطع.
    final id = up.info!.id;
    final good = files.files[id]!;
    files.files[id] = (good.$1, good.$2.sublist(0, good.$2.length - 20), good.$3);

    await expectLater(svc.downloadBackupText(id, passphrase: 'كلمة-سر-قوية-1'),
        throwsA(isA<BackupFormatException>()),
        reason: 'التشفير المصادَق يكشف النسخة الناقصة قبل أي كتابة');
    final snap = readSnapshot(pf);
    expect(snap.bags.length + snap.goals.length + snap.sales.length, 4,
        reason: 'البيانات المحلية لم تُمسّ — لا استرجاع جزئي');
  });
}
