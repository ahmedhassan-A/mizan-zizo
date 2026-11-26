import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/engines/sale_engine.dart';
import 'package:sqlite3/sqlite3.dart';

/// جداول الأهداف والمبيعات (19.3 و19.7): قيود السلامة، الذرية، والترتيب.
void main() {
  late PortfolioDb db;
  setUp(() => db = PortfolioDb.openAt(':memory:'));
  tearDown(() => db.close());

  Bag bag(String id, String grams) => Bag(
        id: id,
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse(grams),
        paidEgpPerGram: Decimal.parse('3000'),
        makingPaidEgp: Decimal.parse('500'),
        boughtAt: DateTime.utc(2026, 10, 1),
      );

  group('الأهداف', () {
    test('حفظ واسترجاع وتحديث وحذف', () {
      db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
      db.upsertGoal(Goal(id: 'g2', metal: 'SILVER', targetGrams: Decimal.parse('500')));
      expect(db.loadGoals().length, 2);

      db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('120'), name: 'جهاز'));
      expect(db.loadGoals().length, 2);
      expect(db.loadGoals().first.targetGrams, Decimal.parse('120'));

      expect(db.removeGoal('g2'), isTrue);
      expect(db.loadGoals().length, 1);
    });

    test('قيد السلامة يرفض معدنًا غير معروف أو وزنًا سالبًا', () {
      expect(
        () => db.upsertGoal(Goal(id: 'g1', metal: 'PLATINUM', targetGrams: Decimal.parse('10'))),
        throwsA(isA<SqliteException>()),
      );
      expect(
        () => db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('-1'))),
        throwsA(isA<SqliteException>()),
      );
      expect(db.loadGoals(), isEmpty);
    });
  });

  group('المبيعات', () {
    test('بيع جزئي يحدث الوزن ويسجل العملية ذريًّا', () {
      db.upsert(bag('b1', '50'));
      const engine = SaleEngine();
      final b = db.loadAll().single;
      final comp = engine.sell(
        holdingGrams: b.weightGrams,
        unitCostEgpPerGram: b.paidEgpPerGram,
        makingPaidEgp: b.makingPaidEgp,
        soldGrams: Decimal.parse('20'),
        grossEgp: Decimal.parse('75000'),
      );
      db.applySale(
        Sale(
          id: 's1',
          bagId: b.id,
          assetCode: b.assetCode,
          soldGrams: Decimal.parse('20'),
          grossEgp: comp.grossEgp,
          feesEgp: comp.feesEgp,
          costBasisEgp: comp.costBasisEgp,
          realizedProfitEgp: comp.realizedProfitEgp,
          soldAt: DateTime.utc(2026, 11, 20),
        ),
        remainingGrams: comp.remainingGrams,
      );

      expect(db.loadAll().single.weightGrams, Decimal.parse('30'));
      final sale = db.loadSales().single;
      expect(sale.realizedProfitEgp, comp.realizedProfitEgp);
      // تكلفة الجرام مع نصيب المصنعية: (50×3000+500)/50 = 3010 → أساس 20 جم = 60,200
      expect(sale.costBasisEgp, Decimal.parse('60200'));
      // الربح: 75,000 − 60,200 = 14,800
      expect(sale.realizedProfitEgp, Decimal.parse('14800'));
    });

    test('لقطة قديمة: بيع على وزن اتغير بعد فتح النموذج يتراجع كله ولا يُسجَّل', () {
      db.upsert(bag('b1', '10'));
      // تغيير خارجي بعد لقطة النموذج (مزامنة أو تحرير آخر): الوزن صار 4 واللقطة 10
      db.upsert(bag('b1', '4'));
      expect(
        () => db.applySale(
          Sale(
            id: 's-stale',
            bagId: 'b1',
            assetCode: 'GOLD_21',
            soldGrams: Decimal.parse('6'),
            grossEgp: Decimal.parse('22000'),
            costBasisEgp: Decimal.parse('18060'),
            realizedProfitEgp: Decimal.parse('3940'),
            soldAt: DateTime.utc(2026, 11, 20),
          ),
          remainingGrams: Decimal.parse('4'),
          expectedBag: bag('b1', '10'),
        ),
        throwsA(isA<StateError>()),
      );
      // التراجع الكامل: القطعة على وزنها الحقيقي ولا عملية بيع سُجِّلت
      expect(db.loadAll().single.weightGrams, Decimal.parse('4'));
      expect(db.loadSales(), isEmpty);
    });

    test('لقطة بنفس الوزن لكن تكلفة اتغيرت: يُرفض ويتراجع (أساس التكلفة من اللقطة)', () {
      db.upsert(bag('b1', '10'));
      // نفس الوزن لكن سعر الجرام اتغير خارجيًّا بعد اللقطة
      final changed = Bag(
        id: 'b1',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('10'),
        paidEgpPerGram: Decimal.parse('3200'),
        makingPaidEgp: Decimal.parse('500'),
        boughtAt: DateTime.utc(2026, 10, 1),
      );
      db.upsert(changed);
      expect(
        () => db.applySale(
          Sale(
            id: 's-stale-cost',
            bagId: 'b1',
            assetCode: 'GOLD_21',
            soldGrams: Decimal.parse('6'),
            grossEgp: Decimal.parse('22000'),
            costBasisEgp: Decimal.parse('18060'),
            realizedProfitEgp: Decimal.parse('3940'),
            soldAt: DateTime.utc(2026, 11, 20),
          ),
          remainingGrams: Decimal.parse('4'),
          expectedBag: bag('b1', '10'),
        ),
        throwsA(isA<StateError>()),
      );
      expect(db.loadAll().single.paidEgpPerGram, Decimal.parse('3200'));
      expect(db.loadSales(), isEmpty);
    });

    test('بيع كلي يحذف القطعة (remainingGrams غائب)', () {
      db.upsert(bag('b1', '10'));
      db.applySale(
        Sale(
          id: 's1',
          bagId: 'b1',
          assetCode: 'GOLD_21',
          soldGrams: Decimal.parse('10'),
          grossEgp: Decimal.parse('40000'),
          costBasisEgp: Decimal.parse('30500'),
          realizedProfitEgp: Decimal.parse('9500'),
          soldAt: DateTime.utc(2026, 11, 20),
        ),
      );
      expect(db.loadAll(), isEmpty);
      expect(db.loadSales().length, 1);
    });

    test('قيد السلامة يرفض كمية مباعة سالبة أو صفرًا ويرجع المعاملة', () {
      db.upsert(bag('b1', '10'));
      expect(
        () => db.applySale(
          Sale(
            id: 's1',
            bagId: 'b1',
            assetCode: 'GOLD_21',
            soldGrams: Decimal.zero,
            grossEgp: Decimal.parse('100'),
            costBasisEgp: Decimal.zero,
            realizedProfitEgp: Decimal.parse('100'),
            soldAt: DateTime.utc(2026, 11, 20),
          ),
        ),
        throwsA(isA<SqliteException>()),
      );
      // رجوع المعاملة: القطعة سليمة ولا عملية مسجلة
      expect(db.loadAll().single.weightGrams, Decimal.parse('10'));
      expect(db.loadSales(), isEmpty);
    });
  });

  group('لقطات الملخص الأسبوعي', () {
    test('لقطة واحدة في اليوم تتحدث عند التكرار', () {
      final t0 = DateTime.utc(2026, 11, 22, 10);
      db.recordSnapshot(Decimal.parse('100000'), now: t0);
      db.recordSnapshot(Decimal.parse('101000'), now: t0.add(const Duration(hours: 3)));
      final old = db.oldestSnapshot(minAge: Duration.zero, now: t0);
      expect(old!.totalEgp, Decimal.parse('101000'));
    });

    test('الملخص لا يظهر قبل 7 أيام من أول لقطة', () {
      final t0 = DateTime.utc(2026, 11, 22, 10);
      db.recordSnapshot(Decimal.parse('100000'), now: t0.subtract(const Duration(days: 3)));
      expect(db.oldestSnapshot(now: t0), isNull);
      db.recordSnapshot(Decimal.parse('95000'), now: t0.subtract(const Duration(days: 8)));
      expect(db.oldestSnapshot(now: t0)!.totalEgp, Decimal.parse('95000'));
    });

    test('لا خلط بين الأختام: التاريخ التجريبي لا يدخل مقارنة حقيقية', () {
      final t0 = DateTime.utc(2026, 11, 22, 10);
      db.recordSnapshot(Decimal.parse('100000'),
          now: t0.subtract(const Duration(days: 8)), stamp: 'demo');
      // لقطة تجريبية قديمة لا تظهر لمقارنة ختمها global
      expect(db.oldestSnapshot(now: t0, stamp: 'global'), isNull);
      expect(db.oldestSnapshot(now: t0, stamp: 'demo')!.totalEgp, Decimal.parse('100000'));
      // تحديث نفس اليوم بختم مختلف يستبدل الختم
      db.recordSnapshot(Decimal.parse('99000'),
          now: t0.subtract(const Duration(days: 8)), stamp: 'global');
      expect(db.oldestSnapshot(now: t0, stamp: 'demo'), isNull);
      expect(db.oldestSnapshot(now: t0, stamp: 'global')!.totalEgp, Decimal.parse('99000'));
    });
  });
}
