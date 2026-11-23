import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';

import 'support/fake_remote.dart';

/// تسلسلات عشوائية بذرة ثابتة لجهازين على المحافظ والمبيعات (الدفعة الذرّية بيع + تحديث القطعة).
/// الأجهزة تنشئ قطعًا بمعرّفات فريدة وتبيع منها فقط (لا تعديل وزن آخر)، فيكون للخادم بعد الاستقرار
/// ثابت صارم: وزن كل قطعة = وزنها الأول − مجموع مبيعاتها على الخادم، ولا بيع بلا قطعته.
/// الفشل يطبع البذرة والخطوات.
void main() {
  const owner = 'u:alice';

  for (var seed = 1; seed <= 60; seed++) {
    test('تقارب جهازين على المحافظ والمبيعات (seed $seed)', () async {
      final rnd = Random(seed);
      final remote = FakeRemote();
      PortfolioDb open() {
        final d = PortfolioDb.openAt(':memory:', ownerId: owner);
        AlertsDb.sharingConnection(d.connection, ownerId: owner);
        return d;
      }

      final devs = [open(), open()];
      final log = <String>[];
      final initial = <String, Decimal>{};
      var counter = 0;
      SyncEngine eng(int i) => SyncEngine(db: devs[i].connection, ownerId: owner, remote: remote);

      try {
        for (var step = 0; step < 40; step++) {
          final d = rnd.nextInt(2);
          switch (rnd.nextInt(8)) {
            case 0 || 1:
              final id = 'b${++counter}';
              final w = Decimal.fromInt(5 + rnd.nextInt(20));
              initial[id] = w;
              devs[d].upsert(Bag(
                id: id,
                assetCode: 'GOLD_21',
                weightGrams: w,
                paidEgpPerGram: Decimal.parse('3000'),
                boughtAt: DateTime.utc(2026, 10, 1),
              ));
              log.add('d$d create $id=$w');
            case 2 || 3:
              final bags = devs[d].loadAll().where((b) => b.weightGrams > Decimal.one).toList();
              if (bags.isEmpty) break;
              final b = bags[rnd.nextInt(bags.length)];
              final sid = 's${++counter}';
              devs[d].applySale(
                Sale(
                  id: sid,
                  bagId: b.id,
                  assetCode: b.assetCode,
                  soldGrams: Decimal.one,
                  grossEgp: Decimal.parse('3500'),
                  costBasisEgp: Decimal.parse('3000'),
                  realizedProfitEgp: Decimal.parse('500'),
                  soldAt: DateTime.utc(2026, 11, 20),
                ),
                remainingGrams: b.weightGrams - Decimal.one,
              );
              log.add('d$d sell $sid from ${b.id} (left ${b.weightGrams - Decimal.one})');
            case 4:
              remote.failPush = !remote.failPush;
              log.add('failPush=${remote.failPush}');
            case 5:
              final ids = remote.data['bags']!.keys.toList();
              remote.hideIds = rnd.nextBool() && ids.isNotEmpty ? {ids[rnd.nextInt(ids.length)]} : {};
              log.add('hide=${remote.hideIds}');
            default:
              remote.dropResponseAfterCommit = rnd.nextInt(4) == 0;
              final r = await eng(d).sync();
              log.add('d$d sync(drop=${remote.dropResponseAfterCommit}) ok=${r.ok} push=${r.pushed}');
          }
        }
        remote
          ..failPush = false
          ..failPull = false
          ..dropResponseAfterCommit = false
          ..hideIds = {}
          ..snapshotIncomplete = false;
        for (var i = 0; i < 6; i++) {
          await eng(i % 2).sync();
        }
        final settle = [await eng(0).sync(), await eng(1).sync()];
        final why = 'seed $seed\n${log.join('\n')}';
        for (final r in settle) {
          expect(r.ok, isTrue, reason: why);
          expect(r.pushed + r.pulledNew + r.pulledUpdated + r.deletedLocal + r.deletedRemote, 0, reason: 'غير مستقر: $why');
        }
        final srvBags = remote.data['bags']!;
        final srvSales = remote.data['sales']!;
        // لا بيع بلا قطعته على الخادم.
        for (final s in srvSales.values) {
          expect(srvBags.containsKey(s['bag_id']), isTrue, reason: 'بيع بلا قطعة ${s['id']}: $why');
        }
        // وزن القطعة على الخادم = الأول − مجموع مبيعاتها (الدفعة الذرّية لم تنقسم قط).
        for (final e in srvBags.entries) {
          var sold = Decimal.zero;
          for (final s in srvSales.values) {
            if (s['bag_id'] == e.key) sold += Decimal.parse('${s['sold_grams']}');
          }
          expect(Decimal.parse('${e.value['weight_grams']}'), initial[e.key]! - sold,
              reason: 'وزن ${e.key} لا يطابق مبيعاته: $why');
        }
        for (final d in devs) {
          expect({for (final b in d.loadAll()) b.id: b.weightGrams},
              {for (final e in srvBags.entries) e.key: Decimal.parse('${e.value['weight_grams']}')},
              reason: 'قطع الجهاز لا تطابق الخادم: $why');
          expect(d.loadSales().map((s) => s.id).toSet(), srvSales.keys.toSet(), reason: 'مبيعات: $why');
        }
      } finally {
        for (final d in devs) {
          d.close();
        }
      }
    });
  }

  test('بيعان متزامنان بالقدر نفسه من كيس واحد: لا يتطابق الوزنان صدفة فيُعدّ البيعان مرة واحدة', () async {
    final remote = FakeRemote();
    PortfolioDb open() {
      final d = PortfolioDb.openAt(':memory:', ownerId: owner);
      AlertsDb.sharingConnection(d.connection, ownerId: owner);
      return d;
    }
    final a = open(), b = open();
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
    Sale sale(String id) => Sale(
          id: id,
          bagId: 'b1',
          assetCode: 'GOLD_21',
          soldGrams: Decimal.one,
          grossEgp: Decimal.parse('3500'),
          costBasisEgp: Decimal.parse('3000'),
          realizedProfitEgp: Decimal.parse('500'),
          soldAt: DateTime.utc(2026, 11, 20),
        );
    // كل جهاز يبيع جرامًا بلا اتصال فيصير وزن كيسه 20 على الجهازين (تطابق صدفة).
    a.applySale(sale('sa'), remainingGrams: Decimal.fromInt(20));
    b.applySale(sale('sb'), remainingGrams: Decimal.fromInt(20));
    await eng(a).sync();
    final rb = await eng(b).sync();
    await eng(a).sync();
    await eng(b).sync();
    expect(rb.conflicts, greaterThan(0), reason: 'التعارض يُعدّ للمستخدم');
    expect(remote.data['sales']!.keys.toSet(), {'sa'}, reason: 'بيع الجهاز الخاسر لا يصل الخادم مضاعفًا');
    expect(Decimal.parse('${remote.data['bags']!['b1']!['weight_grams']}'), Decimal.fromInt(20));
    for (final d in [a, b]) {
      expect(d.loadSales().map((x) => x.id).toList(), ['sa']);
      expect(d.loadAll().single.weightGrams, Decimal.fromInt(20));
    }
    // البيع المتراجَع عنه عملية حقيقية متمايزة: لا يختفي بل يُحفظ كاملًا بمعرّفه وحقوله في التعارضات.
    final saved = SyncEngine.listConflicts(b.connection, owner).where((c) => c.kind == 'sale-rolled-back').toList();
    expect(saved.length, 1);
    expect(saved.single.rowId, 'sb', reason: 'هوية البيع المتراجَع عنه محفوظة وتختلف عن sa');
    final l = saved.single.local!;
    expect(l['id'], 'sb');
    expect(l['bag_id'], 'b1');
    expect(l['asset_code'], 'GOLD_21');
    expect(Decimal.parse('${l['sold_grams']}'), Decimal.one);
    expect(Decimal.parse('${l['gross_egp']}'), Decimal.parse('3500'));
    expect(Decimal.parse('${l['cost_basis_egp']}'), Decimal.parse('3000'));
    expect(Decimal.parse('${l['realized_profit_egp']}'), Decimal.parse('500'));
    expect(l['sold_at'], isNotNull);
    // لا استرجاع آلي للبيع: يحتاج إدخالًا يدويًّا (فجوة محاسبية مفتوحة موثقة).
    expect(SyncEngine.restoreLocalVersion(b.connection, owner, saved.single.id), isFalse);
    expect(b.loadSales().any((x) => x.id == 'sb'), isFalse);
  });

  test('ضياع الرد بعد تثبيت بيع وكيسه: المزامنة التالية لا تكرر البيع ولا تعدّه تعارضًا', () async {
    final remote = FakeRemote();
    final d = PortfolioDb.openAt(':memory:', ownerId: owner);
    AlertsDb.sharingConnection(d.connection, ownerId: owner);
    addTearDown(d.close);
    final e = SyncEngine(db: d.connection, ownerId: owner, remote: remote);
    d.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.fromInt(21),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    await e.sync();
    d.applySale(
      Sale(
        id: 'sx',
        bagId: 'b1',
        assetCode: 'GOLD_21',
        soldGrams: Decimal.one,
        grossEgp: Decimal.parse('3500'),
        costBasisEgp: Decimal.parse('3000'),
        realizedProfitEgp: Decimal.parse('500'),
        soldAt: DateTime.utc(2026, 11, 20),
      ),
      remainingGrams: Decimal.fromInt(20),
    );
    remote.dropResponseAfterCommit = true;
    final lost = await e.sync();
    expect(lost.ok, isFalse);
    expect(remote.data['sales']!.keys.toSet(), {'sx'}, reason: 'الحزمة ثبتت رغم ضياع الرد');
    remote.dropResponseAfterCommit = false;
    final again = await e.sync();
    expect(again.ok, isTrue);
    expect(again.conflicts, 0, reason: 'تعرّف على رفعه السابق بلا تعارض');
    expect(remote.data['sales']!.keys.toSet(), {'sx'});
    expect(Decimal.parse('${remote.data['bags']!['b1']!['weight_grams']}'), Decimal.fromInt(20));
    expect(d.loadSales().map((x) => x.id).toList(), ['sx']);
    expect(SyncEngine.listConflicts(d.connection, owner), isEmpty);
    final third = await e.sync();
    expect(third.pushed + third.pulledNew + third.pulledUpdated, 0);
  });
}
