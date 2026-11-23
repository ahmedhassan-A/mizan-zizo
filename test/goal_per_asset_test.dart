import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:mizan/src/features/wallet/wallet_goals_sales.dart';
import 'package:sqlite3/sqlite3.dart';

import 'support/fake_remote.dart';

/// هدف على أصل محدد (جرامات خام لحيازات الأصل نفسه فقط) مع إبقاء الأهداف القديمة (على المعدن، خالص) كما هي.
void main() {
  const alice = 'u:alice';
  Bag bag(String id, String code, String g) => Bag(
        id: id, assetCode: code, weightGrams: Decimal.parse(g), paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1));
  Goal asset21(String t) => Goal(id: 'g21', metal: 'GOLD', assetCode: 'GOLD_21', targetGrams: Decimal.parse(t), name: 'جواز');
  Goal legacy(String t) => Goal(id: 'gold', metal: 'GOLD', targetGrams: Decimal.parse(t), name: 'قديم');

  group('الحساب', () {
    final bags = [bag('a', 'GOLD_21', '30'), bag('b', 'GOLD_24', '20'), bag('c', 'GOLD_21', '5'), bag('d', 'SILVER_999', '100')];
    test('هدف عيار 21 يعدّ خام عيار 21 فقط (30+5)، ولا يضم 24 ولا الفضة', () {
      expect(goalCurrentGrams(bags, asset21('50')), Decimal.parse('35'));
    });
    test('الهدف القديم بلا أصل يبقى بخالص المعدن كله (السلوك السابق بلا تغيير)', () {
      final expected = pureGramsOfMetal(bags, 'GOLD');
      expect(goalCurrentGrams(bags, legacy('50')), expected);
      expect(expected, isNot(Decimal.parse('55')), reason: 'الخالص لا يساوي الخام: التحويل بين العيارات حاصل في القديم فقط');
    });
  });

  group('التخزين والترحيل', () {
    test('قاعدة v2 فيها هدف قديم: تُرقّى إلى v3 والهدف كما هو بلا أصل ولا يُحذف', () {
      final dir = Directory.systemTemp.createTempSync('mz_goal_mig');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/old.db';
      final raw = sqlite3.open(path);
      raw.execute('''
        CREATE TABLE goals (
          id TEXT PRIMARY KEY, owner_id TEXT NOT NULL DEFAULT 'local',
          metal TEXT NOT NULL CHECK (metal IN ('GOLD','SILVER')),
          target_grams TEXT NOT NULL CHECK (CAST(target_grams AS REAL) > 0),
          name TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
          updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')))''');
      raw.execute("CREATE TABLE bags (id TEXT PRIMARY KEY, owner_id TEXT NOT NULL DEFAULT 'local', weight_grams TEXT NOT NULL, asset_code TEXT NOT NULL, paid_egp_per_gram TEXT NOT NULL, making_paid_egp TEXT NOT NULL DEFAULT '0', bought_at TEXT NOT NULL, note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL DEFAULT '', updated_at TEXT NOT NULL DEFAULT '')");
      raw.execute("INSERT INTO goals (id, owner_id, metal, target_grams, name) VALUES ('g1', 'local', 'GOLD', '75', 'قديم')");
      raw.userVersion = 2;
      raw.close();

      final db = PortfolioDb.openAt(path);
      addTearDown(db.close);
      final g = db.loadGoals().single;
      expect(g.id, 'g1');
      expect(g.metal, 'GOLD');
      expect(g.assetCode, isNull, reason: 'لا إعادة تفسير صامتة');
      expect(g.targetGrams, Decimal.parse('75'));
      expect(g.isLegacyMetalGoal, isTrue);
      expect(db.connection.userVersion, PortfolioDb.kSchemaVersion);
      db.upsertGoal(asset21('50'));
      expect(db.loadGoals().map((x) => x.assetCode), [null, 'GOLD_21']);
    });

    test('أصل لا يطابق المعدن أو غير معروف: يُرفض ولا يُكتب شيء', () {
      final db = PortfolioDb.openAt(':memory:');
      addTearDown(db.close);
      expect(() => db.upsertGoal(Goal(id: 'x', metal: 'SILVER', assetCode: 'GOLD_21', targetGrams: Decimal.one)), throwsArgumentError);
      expect(() => db.upsertGoal(Goal(id: 'y', metal: 'GOLD', assetCode: 'GOLD_99', targetGrams: Decimal.one)), throwsArgumentError);
      expect(db.loadGoals(), isEmpty);
    });
  });

  group('النسخ الاحتياطي', () {
    test('دورة كاملة تحفظ الأصل، والهدف القديم يبقى بلا أصل', () {
      final pf = PortfolioDb.openAt(':memory:');
      final al = AlertsDb.openAt(':memory:');
      addTearDown(pf.close);
      addTearDown(al.close);
      pf.upsertGoal(asset21('50'));
      pf.upsertGoal(legacy('60'));
      final text = encodeBackup(readSnapshot(pf), now: DateTime.utc(2026, 11, 23));
      final back = decodeBackup(text);
      final byId = {for (final g in back.snapshot.goals) g.id: g};
      expect(byId['g21']!.assetCode, 'GOLD_21');
      expect(byId['gold']!.assetCode, isNull);
    });
    test('ملف بصيغة أقدم بلا assetCode يُقرأ كهدف قديم (لا فشل ولا تفسير جديد)', () {
      final pf = PortfolioDb.openAt(':memory:');
      addTearDown(pf.close);
      pf.upsertGoal(legacy('60'));
      final text = encodeBackup(readSnapshot(pf), now: DateTime.utc(2026, 11, 23));
      expect(jsonDecode(text)['payload']['goals'][0].containsKey('assetCode'), isFalse);
      expect(decodeBackup(text).snapshot.goals.single.assetCode, isNull);
    });
    test('أصل مجهول في الملف: ملف تالف', () {
      final pf = PortfolioDb.openAt(':memory:');
      addTearDown(pf.close);
      pf.upsertGoal(asset21('50'));
      final root = jsonDecode(encodeBackup(readSnapshot(pf), now: DateTime.utc(2026, 11, 23))) as Map<String, dynamic>;
      (root['payload']['goals'][0] as Map<String, dynamic>)['assetCode'] = 'GOLD_99';
      expect(() => decodeBackup(jsonEncode(root)), throwsA(isA<BackupFormatException>()));
    });
  });

  group('المزامنة', () {
    late PortfolioDb db;
    late FakeRemote remote;
    setUp(() {
      db = PortfolioDb.openAt(':memory:', ownerId: alice);
      AlertsDb.sharingConnection(db.connection, ownerId: alice);
      remote = FakeRemote();
    });
    tearDown(() => db.close());
    SyncEngine engine() => SyncEngine(db: db.connection, ownerId: alice, remote: remote);

    test('هدف الأصل يُدفع بـ asset_code ثم لا شيء في المرة التالية', () async {
      db.upsertGoal(asset21('50'));
      expect((await engine().sync()).pushed, 1);
      expect(remote.data['goals']!['g21']!['asset_code'], 'GOLD_21');
      final r2 = await engine().sync();
      expect(r2.pushed + r2.pulledNew + r2.pulledUpdated, 0);
    });

    test('جهاز آخر يسحب هدف الأصل كاملًا', () async {
      db.upsertGoal(asset21('50'));
      await engine().sync();
      final db2 = PortfolioDb.openAt(':memory:', ownerId: alice);
      addTearDown(db2.close);
      AlertsDb.sharingConnection(db2.connection, ownerId: alice);
      final r = await SyncEngine(db: db2.connection, ownerId: alice, remote: remote).sync();
      expect(r.ok, isTrue);
      expect(db2.loadGoals().single.assetCode, 'GOLD_21');
    });

    test('هدف قديم متزامن قبل الترقية: لا تعارض كاذب ولا دفع جديد بعد الترقية (المحتوى القانوني لا يتغير)', () async {
      db.upsertGoal(legacy('60'));
      await engine().sync();
      expect(remote.data['goals']!['gold']!['asset_code'], isNull);
      // نحاكي ما كتبه الإصدار السابق: محتوى مرتبط بلا مفتاح asset_code أصلًا.
      final row = db.connection.select("SELECT content FROM sync_state WHERE tbl = 'goals' AND row_id = 'gold'").single;
      final old = (jsonDecode(row['content'] as String) as Map<String, dynamic>)..remove('asset_code');
      db.connection.execute("UPDATE sync_state SET content = ? WHERE tbl = 'goals' AND row_id = 'gold'", [jsonEncode(old)]);
      final r = await engine().sync();
      expect(r.ok, isTrue);
      expect(r.pushed + r.pulledUpdated + r.conflicts, 0);
    });

    test('صف بعيد من مخطط قديم بلا مفتاح asset_code يُقرأ كهدف قديم', () async {
      remote.data['goals']!['gold'] = {
        'id': 'gold', 'metal': 'GOLD', 'target_grams': '60.000000', 'name': 'قديم',
        'created_at': '2026-11-20T10:00:00+00:00', 'updated_at': '2026-11-20T10:00:00+00:00', 'rev': 5,
      };
      expect((await engine().sync()).ok, isTrue);
      expect(db.loadGoals().single.assetCode, isNull);
    });

    test('تحويل هدف قديم إلى أصل صراحةً يُدفع كتعديل عادي', () async {
      db.upsertGoal(legacy('60'));
      await engine().sync();
      db.upsertGoal(Goal(id: 'gold', metal: 'GOLD', assetCode: 'GOLD_21', targetGrams: Decimal.parse('60'), name: 'قديم'));
      final r = await engine().sync();
      expect(r.ok, isTrue);
      expect(r.pushed, 1);
      expect(remote.data['goals']!['gold']!['asset_code'], 'GOLD_21');
    });

    test('تعديل متزامن لنفس الهدف على جهازين: الخادم يفوز، نسخة الخاسر تُحفظ بالعيار، لا دمج صامت', () async {
      db.upsertGoal(asset21('50'));
      await engine().sync();
      final db2 = PortfolioDb.openAt(':memory:', ownerId: alice);
      addTearDown(db2.close);
      AlertsDb.sharingConnection(db2.connection, ownerId: alice);
      SyncEngine e2() => SyncEngine(db: db2.connection, ownerId: alice, remote: remote);
      expect((await e2().sync()).ok, isTrue);
      // جهاز 1 يغيّر العيار إلى 24 ويرفع أولًا.
      db.upsertGoal(Goal(id: 'g21', metal: 'GOLD', assetCode: 'GOLD_24', targetGrams: Decimal.parse('50'), name: 'خاتم'));
      expect((await engine().sync()).pushed, 1);
      // جهاز 2 (لم يسحب بعد) يغيّر الوزن فقط ويرفع: تعارض.
      db2.upsertGoal(Goal(id: 'g21', metal: 'GOLD', assetCode: 'GOLD_21', targetGrams: Decimal.parse('80'), name: 'خاتم'));
      final r = await e2().sync();
      expect(r.conflicts, 1);
      expect(remote.data['goals']!['g21']!['asset_code'], 'GOLD_24');
      expect(db2.loadGoals().single.assetCode, 'GOLD_24');
      expect(db2.loadGoals().single.targetGrams, Decimal.parse('50'));
      final saved = db2.connection.select('SELECT * FROM sync_conflicts').single;
      expect(jsonEncode(saved.values.toList()), contains('GOLD_21'));
      expect(jsonEncode(saved.values.toList()), contains('80'));
    });
  });
}
