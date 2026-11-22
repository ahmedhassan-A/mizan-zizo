import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';

/// عزل المالكين على قاعدة واحدة: قراءة وكتابة وحذف وتصدير واستعادة وتبديل حساب.
/// هذا اختبار محلي لطبقة SQLite، وليس اعتمادًا لأمان الإنتاج (RLS يُختبر منفصلًا على الخادم).
void main() {
  late Directory dir;
  late String path;
  final now = DateTime.utc(2026, 11, 22, 12);

  Bag bag(String id, String w) => Bag(
        id: id,
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse(w),
        paidEgpPerGram: Decimal.parse('3500'),
        boughtAt: DateTime.utc(2026, 5, 1),
      );
  Sale sale(String id, String bagId) => Sale(
        id: id,
        bagId: bagId,
        assetCode: 'GOLD_21',
        soldGrams: Decimal.parse('1'),
        grossEgp: Decimal.parse('3600'),
        feesEgp: Decimal.zero,
        costBasisEgp: Decimal.parse('3500'),
        realizedProfitEgp: Decimal.parse('100'),
        soldAt: DateTime.utc(2026, 9, 1),
      );
  AlertRule rule(String id) => AlertRule(
        id: id,
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        direction: AlertDirection.above,
        thresholdEgp: Decimal.parse('3000'),
      );

  setUp(() {
    dir = Directory.systemTemp.createTempSync('mizan_owner_');
    path = '${dir.path}/mizan.db';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  PortfolioDb open(String owner) => PortfolioDb.openAt(path, ownerId: owner);
  void seed(String owner, String tag) {
    final p = open(owner);
    final a = AlertsDb.sharingConnection(p.connection, ownerId: owner);
    p.upsert(bag('$tag-b', '10'));
    p.upsertGoal(Goal(id: '$tag-g', metal: 'GOLD', targetGrams: Decimal.parse('50'), name: tag));
    p.applySale(sale('$tag-s', '$tag-b'), remainingGrams: Decimal.parse('9'));
    a.upsertRule(rule('$tag-a'));
    p.connection.dispose();
  }

  test('قراءة وتصدير كل مالك لا يريان إلا بياناتهما، وتبديل الحساب على نفس الملف', () {
    seed('u:a', 'A');
    seed('u:b', 'B');
    final a = open('u:a');
    final sa = readSnapshot(a);
    expect(sa.bags.map((b) => b.id), ['A-b']);
    expect(sa.goals.map((g) => g.id), ['A-g']);
    expect(sa.sales.map((s) => s.id), ['A-s']);
    expect(sa.alerts.map((r) => r.id), ['A-a']);
    expect(encodeBackup(sa, now: now).contains('B-'), isFalse);
    a.connection.dispose();
    final b = open('u:b'); // تبديل الحساب
    expect(readSnapshot(b).bags.map((x) => x.id), ['B-b']);
    expect(encodeBackup(readSnapshot(b), now: now).contains('A-'), isFalse);
    b.connection.dispose();
    final guest = open('local');
    expect(readSnapshot(guest).total, 0);
    guest.connection.dispose();
  });

  test('استعادة ملف مالك آخر بنفس المعرفات ترفض كلها ولا تمس أيًّا من المالكين', () {
    seed('u:a', 'A');
    seed('u:b', 'B');
    final fromA = decodeBackup(encodeBackup(readSnapshot(open('u:a')), now: now)).snapshot;
    final b = open('u:b');
    final beforeB = encodeBackup(readSnapshot(b), now: now);
    for (final m in RestoreMode.values) {
      expect(() => applyRestore(b, fromA, m), throwsA(anything)); // تصادم المعرفات عبر المالكين
    }
    expect(encodeBackup(readSnapshot(b), now: now).replaceAll(RegExp(r'"createdAt".*'), ''),
        beforeB.replaceAll(RegExp(r'"createdAt".*'), ''));
    b.connection.dispose();
    final a = open('u:a');
    expect(readSnapshot(a).bags.map((x) => x.id), ['A-b']);
    a.connection.dispose();
  });

  test('استعادة ملف ببيانات مالكها بمعرفات لا تتصادم تعمل لمالك ثانٍ دون المساس بالأول', () {
    seed('u:a', 'A');
    final b = open('u:b');
    final fresh = BackupSnapshot(bags: [bag('B-new', '3')]);
    applyRestore(b, fresh, RestoreMode.replace);
    expect(readSnapshot(b).bags.map((x) => x.id), ['B-new']);
    b.connection.dispose();
    final a = open('u:a');
    expect(readSnapshot(a).total, 4);
    a.connection.dispose();
  });

  test('الحذف والتعديل بمعرف مالك آخر لا يعمل', () {
    seed('u:a', 'A');
    final b = open('u:b');
    expect(b.remove('A-b'), isFalse);
    expect(b.removeGoal('A-g'), isFalse);
    final al = AlertsDb.sharingConnection(b.connection, ownerId: 'u:b');
    expect(al.removeRule('A-a'), isFalse);
    b.connection.dispose();
    final a = open('u:a');
    expect(readSnapshot(a).total, 4);
    a.connection.dispose();
  });

  test('كتابة بمعرف يخص مالكًا آخر ترمي ولا تعدّل صف الآخر', () {
    seed('u:a', 'A');
    final b = open('u:b');
    final al = AlertsDb.sharingConnection(b.connection, ownerId: 'u:b');
    expect(() => b.upsert(bag('A-b', '999')), throwsA(anything));
    expect(() => b.upsertGoal(Goal(id: 'A-g', metal: 'GOLD', targetGrams: Decimal.parse('1'), name: 'x')), throwsA(anything));
    expect(() => al.upsertRule(rule('A-a')), throwsA(anything));
    expect(() => b.restoreSale(sale('A-s', 'A-b')), throwsA(anything));
    b.connection.dispose();
    final a = open('u:a');
    final s = readSnapshot(a);
    expect(s.bags.single.weightGrams, Decimal.parse('9'));
    expect(s.goals.single.name, 'A');
    expect(s.sales.length, 1);
    a.connection.dispose();
  });
}
