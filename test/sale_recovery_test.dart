import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';

import 'support/fake_remote.dart';

/// استرجاع بيع تم التراجع عنه بعد تعارض: بتأكيد المستخدم فقط، بمعرّفه وبياناته الأصلية، ويتحقق من رصيد الكيس.
void main() {
  const owner = 'u:alice';

  Future<({FakeRemote remote, PortfolioDb a, PortfolioDb b, SyncEngine Function(PortfolioDb) eng, int cid})> scenario(
      {String soldAtB = '2026-11-20T00:00:00.000Z', Decimal? grossB, String? pathB}) async {
    final remote = FakeRemote();
    PortfolioDb open([String path = ':memory:']) {
      final d = PortfolioDb.openAt(path, ownerId: owner);
      AlertsDb.sharingConnection(d.connection, ownerId: owner);
      return d;
    }

    final a = open(), b = open(pathB ?? ':memory:');
    addTearDown(a.close);
    addTearDown(b.close);
    SyncEngine eng(PortfolioDb d) => SyncEngine(db: d.connection, ownerId: owner, remote: remote);
    a.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.fromInt(21),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    await eng(a).sync();
    await eng(b).sync();
    Sale sale(String id, DateTime at, Decimal gross) => Sale(
          id: id,
          bagId: 'b1',
          assetCode: 'GOLD_21',
          soldGrams: Decimal.one,
          grossEgp: gross,
          feesEgp: Decimal.parse('25'),
          costBasisEgp: Decimal.parse('3000'),
          realizedProfitEgp: gross - Decimal.parse('3025'),
          soldAt: at,
        );
    a.applySale(sale('sa', DateTime.utc(2026, 11, 20), Decimal.parse('3500')), remainingGrams: Decimal.fromInt(20));
    b.applySale(sale('sb', DateTime.parse(soldAtB), grossB ?? Decimal.parse('3500')), remainingGrams: Decimal.fromInt(20));
    await eng(a).sync();
    await eng(b).sync();
    final cid = SyncEngine.listConflicts(b.connection, owner).singleWhere((c) => c.kind == 'sale-rolled-back').id;
    return (remote: remote, a: a, b: b, eng: eng, cid: cid);
  }

  test('«تمت المراجعة» وحدها لا تحسم بيعًا متراجَعًا عنه: يبقى غير محسوب', () async {
    final s = await scenario();
    SyncEngine.markConflictReviewed(s.b.connection, owner, s.cid);
    final c = SyncEngine.listConflicts(s.b.connection, owner).singleWhere((x) => x.id == s.cid);
    expect(c.seen, isTrue);
    expect(c.resolution, isNull, reason: 'لا kept-server لبيع خارج الدفتر');
    expect(c.isUnresolvedSale, isTrue);
    expect(s.b.loadSales().map((x) => x.id), ['sa']);
  });

  test('مكرر محتمل (نفس الكيس والجرامات والإجمالي والتاريخ): لا تعديل بلا تأكيد صريح، وبالتأكيد يُسجَّل بمعرّفه وتاريخه الأصليين', () async {
    final s = await scenario();
    final chk = SyncEngine.checkSaleRecovery(s.b.connection, owner, s.cid);
    expect(chk.status, SaleRecoveryStatus.possibleDuplicate);
    final noConfirm = SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid);
    expect(noConfirm.status, SaleRecoveryStatus.possibleDuplicate);
    expect(s.b.loadSales().map((x) => x.id), ['sa'], reason: 'لا تعديل بلا تأكيد');
    expect(s.b.loadAll().single.weightGrams, Decimal.fromInt(20));

    final done = SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid, confirmDistinct: true);
    expect(done.status, SaleRecoveryStatus.recorded);
    final sb = s.b.loadSales().singleWhere((x) => x.id == 'sb');
    expect(sb.soldAt.toUtc(), DateTime.utc(2026, 11, 20), reason: 'التاريخ الأصلي بلا إعادة كتابة');
    expect(sb.grossEgp, Decimal.parse('3500'));
    expect(sb.feesEgp, Decimal.parse('25'));
    expect(sb.costBasisEgp, Decimal.parse('3000'));
    expect(sb.realizedProfitEgp, Decimal.parse('475'), reason: 'الربح كما سُجّل أصلًا');
    expect(s.b.loadAll().single.weightGrams, Decimal.fromInt(19), reason: 'خُصم من رصيد الكيس الحالي');
    final c = SyncEngine.listConflicts(s.b.connection, owner).singleWhere((x) => x.id == s.cid);
    expect(c.resolution, 'sale-re-recorded');
    expect(c.isUnresolvedSale, isFalse);

    // مرة ثانية: لا يتكرر.
    final again = SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid, confirmDistinct: true);
    expect(again.status, SaleRecoveryStatus.alreadyRecorded);
    expect(s.b.loadAll().single.weightGrams, Decimal.fromInt(19));

    // تتقارب الأجهزة والخادم: البيعان والوزن 19، بلا تعارض جديد.
    for (var i = 0; i < 3; i++) {
      await s.eng(s.b).sync();
      await s.eng(s.a).sync();
    }
    expect(s.remote.data['sales']!.keys.toSet(), {'sa', 'sb'});
    expect(Decimal.parse('${s.remote.data['bags']!['b1']!['weight_grams']}'), Decimal.fromInt(19));
    expect(s.a.loadAll().single.weightGrams, Decimal.fromInt(19));
    expect(s.a.loadSales().map((x) => x.id).toSet(), {'sa', 'sb'});
    final r1 = await s.eng(s.a).sync();
    final r2 = await s.eng(s.b).sync();
    expect(r1.pushed + r1.pulledNew + r1.pulledUpdated + r2.pushed + r2.pulledNew + r2.pulledUpdated, 0);
  });

  test('بيع بتفاصيل مختلفة (ليس مكررًا محتملًا): يُسجَّل بتأكيد المستخدم العادي بلا طلب تأكيد تكرار', () async {
    final s = await scenario(soldAtB: '2026-11-21T10:00:00.000Z', grossB: Decimal.parse('3600'));
    expect(SyncEngine.checkSaleRecovery(s.b.connection, owner, s.cid).status, SaleRecoveryStatus.ok);
    final done = SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid);
    expect(done.status, SaleRecoveryStatus.recorded);
    expect(s.b.loadSales().singleWhere((x) => x.id == 'sb').soldAt.toUtc(), DateTime.utc(2026, 11, 21, 10));
  });

  test('رصيد الكيس الحالي لا يكفي: لا تعديل ويبقى غير محسوم', () async {
    final s = await scenario(soldAtB: '2026-11-21T10:00:00.000Z');
    // الكيس نزل بعد ذلك إلى أقل من جرام البيع (مثال: 0.5 جم).
    s.b.connection.execute("UPDATE bags SET weight_grams = '0.5' WHERE id = 'b1'");
    final r = SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid);
    expect(r.status, SaleRecoveryStatus.insufficientBalance);
    expect(s.b.loadSales().map((x) => x.id), ['sa']);
    expect(s.b.loadAll().single.weightGrams, Decimal.parse('0.5'));
    final c = SyncEngine.listConflicts(s.b.connection, owner).singleWhere((x) => x.id == s.cid);
    expect(c.isUnresolvedSale, isTrue);
  });

  test('الكيس غير موجود: لا تعديل ويبقى غير محسوم', () async {
    final s = await scenario(soldAtB: '2026-11-21T10:00:00.000Z');
    s.b.connection.execute("DELETE FROM sales WHERE id = 'sa'");
    s.b.connection.execute("DELETE FROM bags WHERE id = 'b1'");
    final r = SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid);
    expect(r.status, SaleRecoveryStatus.bagMissing);
    expect(s.b.loadSales(), isEmpty);
  });

  test('إقرار صريح بأن البيع مكرر: تُحفظ بياناته ولا يتغير الدفتر، ويُحسم بقرار المستخدم لا بالمراجعة', () async {
    final s = await scenario();
    expect(SyncEngine.declareSaleDuplicate(s.b.connection, owner, s.cid), isTrue);
    final c = SyncEngine.listConflicts(s.b.connection, owner).singleWhere((x) => x.id == s.cid);
    expect(c.resolution, 'sale-declared-duplicate');
    expect(c.local!['id'], 'sb', reason: 'البيانات الأصلية محفوظة');
    expect(c.isUnresolvedSale, isFalse);
    expect(s.b.loadSales().map((x) => x.id), ['sa']);
    expect(SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid, confirmDistinct: true).status,
        SaleRecoveryStatus.notRecoverable);
    expect(SyncEngine.declareSaleDuplicate(s.b.connection, owner, s.cid), isFalse, reason: 'لا يُقرّ مرتين');
  });

  test('ذرّية: لو فشل خصم رصيد الكيس في منتصف المعاملة لا يبقى بيع ولا قرار (تراجع كامل)', () async {
    final s = await scenario();
    s.b.connection.execute(
        "CREATE TRIGGER fail_bag BEFORE UPDATE OF weight_grams ON bags BEGIN SELECT RAISE(ABORT, 'boom'); END");
    expect(() => SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid, confirmDistinct: true), throwsA(anything));
    expect(s.b.loadSales().map((x) => x.id), ['sa'], reason: 'لم يُدرج البيع');
    expect(s.b.loadAll().single.weightGrams, Decimal.fromInt(20));
    final c = SyncEngine.listConflicts(s.b.connection, owner).singleWhere((x) => x.id == s.cid);
    expect(c.isUnresolvedSale, isTrue, reason: 'يبقى غير محسوم، لا قرار نصف مكتمل');
    s.b.connection.execute('DROP TRIGGER fail_bag');
    // بعد زوال العطل ينجح مرة واحدة بلا أثر من المحاولة الفاشلة.
    expect(SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid, confirmDistinct: true).status, SaleRecoveryStatus.recorded);
    expect(s.b.loadAll().single.weightGrams, Decimal.fromInt(19));
  });

  test('إعادة تشغيل التطبيق: الحالة تبقى، إعادة المحاولة لا تخصم ثانية، والمزامنة تتقارب بلا تعارض جديد', () async {
    final dir = Directory.systemTemp.createTempSync('mizan_recov');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/b.db';
    final s = await scenario(pathB: path);
    expect(SyncEngine.recordRolledBackSale(s.b.connection, owner, s.cid, confirmDistinct: true).status, SaleRecoveryStatus.recorded);
    s.b.close();

    final b2 = PortfolioDb.openAt(path, ownerId: owner);
    AlertsDb.sharingConnection(b2.connection, ownerId: owner);
    addTearDown(b2.close);
    expect(b2.loadAll().single.weightGrams, Decimal.fromInt(19));
    final sb = b2.loadSales().singleWhere((x) => x.id == 'sb');
    expect(sb.costBasisEgp, Decimal.parse('3000'));
    expect(sb.soldAt.toUtc(), DateTime.utc(2026, 11, 20));
    expect(SyncEngine.recordRolledBackSale(b2.connection, owner, s.cid, confirmDistinct: true).status, SaleRecoveryStatus.alreadyRecorded);
    expect(b2.loadAll().single.weightGrams, Decimal.fromInt(19));
    for (var i = 0; i < 3; i++) {
      await s.eng(b2).sync();
      await s.eng(s.a).sync();
    }
    expect(s.remote.data['sales']!.keys.toSet(), {'sa', 'sb'});
    expect(Decimal.parse('${s.remote.data['bags']!['b1']!['weight_grams']}'), Decimal.fromInt(19));
    expect(s.a.loadAll().single.weightGrams, Decimal.fromInt(19));
    final sbA = s.a.loadSales().singleWhere((x) => x.id == 'sb');
    expect(sbA.costBasisEgp, Decimal.parse('3000'));
    expect(sbA.soldAt.toUtc(), DateTime.utc(2026, 11, 20));
    expect(SyncEngine.listConflicts(b2.connection, owner).where((c) => c.isUnresolvedSale), isEmpty);
  });
}
