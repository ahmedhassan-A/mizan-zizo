import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';

import 'support/fake_remote.dart';

/// فشل الكتابة المحلية داخل المزامنة (قرص ممتلئ/قفل/تلف): لا نجاح كاذب، لا فقد، لا ربط نصفي،
/// والمحاولة التالية تتقارب بلا تكرار رفع. الفشل يُحاكى بمشغّل يرمي في الجدول المعني.
void main() {
  const alice = 'u:alice';
  late PortfolioDb db;
  late FakeRemote remote;

  SyncEngine engine() => SyncEngine(db: db.connection, ownerId: alice, remote: remote);
  int count(String sql) => db.connection.select(sql).first.values.first as int;

  setUp(() {
    db = PortfolioDb.openAt(':memory:', ownerId: alice);
    AlertsDb.sharingConnection(db.connection, ownerId: alice);
    remote = FakeRemote();
  });
  tearDown(() => db.close());

  Bag bag(String id, String grams) => Bag(
        id: id,
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse(grams),
        paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1),
      );

  Map<String, Object?> remoteGoal() => {
        'id': 'g9', 'metal': 'GOLD', 'target_grams': '100.000000', 'name': 'من جهاز آخر',
        'created_at': '2026-11-20T10:00:00+00:00', 'updated_at': '2026-11-20T10:00:00+00:00', 'rev': 5,
      };
  Map<String, Object?> remoteBag() => {
        'id': 'b9', 'asset_code': 'GOLD_21', 'weight_grams': '20.000000', 'paid_egp_per_gram': '3000.000000',
        'making_paid_egp': '0.000000', 'bought_at': '2026-10-01T00:00:00+00:00', 'note': '',
        'created_at': '2026-11-20T10:00:00+00:00', 'updated_at': '2026-11-20T10:00:00+00:00', 'rev': 6,
      };

  test('فشل كتابة محلية أثناء السحب: لا نجاح كاذب، المطابقة كلها تتراجع (حتى الجداول السابقة)، ثم تتقارب', () async {
    remote.data['goals']!['g9'] = remoteGoal();
    remote.data['bags']!['b9'] = remoteBag();
    db.connection.execute("CREATE TRIGGER f1 BEFORE INSERT ON bags BEGIN SELECT RAISE(ABORT, 'disk'); END");
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(r.failures.single, contains('تعذرت المطابقة المحلية'));
    expect(db.loadAll(), isEmpty);
    expect(db.loadGoals(), isEmpty, reason: 'لا تثبيت جزئي لجدول آخر');
    expect(count('SELECT COUNT(*) FROM sync_state'), 0, reason: 'لا ربط نصفي');
    expect(count('SELECT COUNT(*) FROM sync_tombstones'), 0);
    expect(remote.data['bags']!.containsKey('b9'), isTrue, reason: 'الخادم لم يُمس');
    db.connection.execute('DROP TRIGGER f1');
    final r2 = await engine().sync();
    expect(r2.ok, isTrue);
    expect(db.loadAll().map((b) => b.id), ['b9']);
    expect(db.loadGoals().map((g) => g.id), ['g9']);
  });

  test('الرفع نجح لكن تسجيل النتيجة محليًّا فشل: فشل معلن بلا عدّ رفع كاذب، الصف المحلي سليم، والتالية بلا رفع مكرر', () async {
    await engine().sync(); // ينشئ جداول الحالة
    db.upsert(bag('b1', '10'));
    db.connection.execute("CREATE TRIGGER f2 BEFORE INSERT ON sync_state BEGIN SELECT RAISE(ABORT, 'disk'); END");
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(r.failures.any((f) => f.contains('تعذر تسجيل نتيجة الرفع')), isTrue);
    expect(r.pushed, 0, reason: 'لم يُسجَّل رفع لم يثبت محليًّا');
    expect(db.loadAll().single.weightGrams, Decimal.parse('10'));
    expect(remote.data['bags']!.containsKey('b1'), isTrue, reason: 'الخادم قبل الدفعة فعلًا');
    final pushesBefore = remote.pushes;
    db.connection.execute('DROP TRIGGER f2');
    final r2 = await engine().sync();
    expect(r2.ok, isTrue);
    expect(remote.pushes, pushesBefore, reason: 'نفس المحتوى: يُربط بلا رفع ثانٍ');
    expect(count('SELECT COUNT(*) FROM sync_state'), 1);
    expect(remote.data['bags']!.length, 1, reason: 'بلا تكرار');
  });

  test('فشل كتابة محلية أثناء حذف بعيد: لا يُحذف شيء محليًّا جزئيًّا ويبقى المعلَن فشلًا', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    remote.serverDelete('bags', 'b1');
    db.connection.execute("CREATE TRIGGER f3 BEFORE DELETE ON bags BEGIN SELECT RAISE(ABORT, 'disk'); END");
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(db.loadAll().map((b) => b.id), ['b1'], reason: 'الصف المحلي باقٍ، لا فقد صامت');
    db.connection.execute('DROP TRIGGER f3');
    final r2 = await engine().sync();
    expect(r2.ok, isTrue);
    expect(db.loadAll(), isEmpty, reason: 'بعد زوال العطل يتقارب إلى حذف الخادم المؤكد');
  });
}
