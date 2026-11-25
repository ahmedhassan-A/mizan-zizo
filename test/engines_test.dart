import 'flutter_test_config.dart' show kTestNow;
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/core/money/money.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/engines/goal_engine.dart';
import 'package:mizan/src/engines/jewelry_engine.dart';
import 'package:mizan/src/engines/portfolio_engine.dart';
import 'package:mizan/src/engines/sale_engine.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';

Decimal d(String s) => Decimal.parse(s);

/// تقريب عشري للمقارنة بسكتين (التقريب عند العرض فقط — 9.5).
void expectClose(Decimal actual, String expected, {String tolerance = '0.01'}) {
  final diff = (actual - d(expected)).abs();
  expect(diff <= d(tolerance), isTrue,
      reason: 'expected ~$expected but got $actual');
}

void main() {
  final deriver = PriceDeriver(PricingConfig.defaults);

  group('اشتقاق الأسعار — الفصل 9', () {
    test('مثال 1: جرام عيار 21 من السوق العالمي', () {
      final gold24 = deriver.goldGramRaw(d('2600'), d('50'), 24);
      // 2600 ÷ 31.1034768 × 50 (طريقة مستقلة)
      final expected24 = (d('2600') / AssetConstants.troyOunceGrams).toDecimal(scaleOnInfinitePrecision: 28) * d('50');
      expect(gold24, expected24);
      expectClose(gold24, '4179.62', tolerance: '0.5');

      final gold21 = deriver.goldGramRaw(d('2600'), d('50'), 21);
      expect(gold21, gold24 * d('0.875'));
      expectClose(gold21, '3657.17', tolerance: '0.5');
    });

    test('شراء وبيع بالعلاوة والخصم (9.4)', () {
      final cfg = PriceDeriver(PricingConfig(
        buyPremiumPct: d('1'),
        scrapDiscountPct: d('2'),
      ));
      final raw = cfg.goldGramRaw(d('2600'), d('50'), 21);
      final board = cfg.derive(SpotBundle(
        xauUsd: d('2600'),
        xagUsd: d('31'),
        usdEgp: d('50'),
        fxToEgp: const {},
        capturedAt: kTestNow,
        stamp: SourceStamp.demo,
      ));
      final q = board['GOLD_21']!;
      expect(q.buyEgp, raw * d('1.01'));
      expect(q.sellEgp, raw * d('0.98'));
      expect(q.isEstimated, isTrue);
    });

    test('مثال 2: جنيه الذهب = 8 جرامات عيار 21', () {
      final board = deriver.derive(SpotBundle(
        xauUsd: d('2600'),
        xagUsd: d('31'),
        usdEgp: d('50'),
        fxToEgp: const {},
        capturedAt: kTestNow,
        stamp: SourceStamp.demo,
      ));
      final pound = board['GOLD_POUND']!;
      final gold21 = board['GOLD_21']!;
      expect(pound.rawEgp, gold21.rawEgpPerGram! * d('8'));
      expect(pound.equivalentGramPrice, gold21.rawEgpPerGram);
    });

    test('مثال 3: جرام الفضة 925', () {
      final board = deriver.derive(SpotBundle(
        xauUsd: d('2600'),
        xagUsd: d('31'),
        usdEgp: d('50'),
        fxToEgp: const {},
        capturedAt: kTestNow,
        stamp: SourceStamp.demo,
      ));
      expectClose(board['SILVER_925']!.rawEgpPerGram!, '46.10', tolerance: '0.05');
    });

    test('الأوقية تظهر بالدولار والجنيه (9.1أ)', () {
      final board = deriver.derive(SpotBundle(
        xauUsd: d('2600'),
        xagUsd: d('31'),
        usdEgp: d('50'),
        fxToEgp: const {},
        capturedAt: kTestNow,
        stamp: SourceStamp.demo,
      ));
      final oz = board['GOLD_OUNCE']!;
      expect(oz.globalUsd, d('2600'));
      expectClose(oz.rawEgp!, '130000', tolerance: '1');
    });

    test('مثال 12: نسبة التغير ومصيدة 0.00%', () {
      final now = kTestNow;
      SpotBundle bundle() => SpotBundle(
            xauUsd: d('2600'),
            xagUsd: d('31'),
            usdEgp: d('50'),
            fxToEgp: const {},
            capturedAt: now,
            stamp: SourceStamp.demo,
          );
      // لا إغلاق سابق: التغير null («—»)
      final noPrev = deriver.derive(bundle());
      expect(noPrev['GOLD_21']!.changePct, isNull);
      // إغلاق 3650 والحالي ≈3657.17: نحو 0.195%
      final withPrev = deriver.derive(bundle(), prevCloseEgp: {'GOLD_21': d('3650')});
      expectClose(withPrev['GOLD_21']!.changePct!, '0.195', tolerance: '0.01');
      // إغلاق مساوٍ للحالي: صفر محسوب حقيقي مسموح
      final raw = withPrev['GOLD_21']!.rawEgpPerGram!;
      final zeroChange = deriver.derive(bundle(), prevCloseEgp: {'GOLD_21': raw});
      expect(zeroChange['GOLD_21']!.changePct, Decimal.zero);
    });

    test('حالات القِدم (9.9)', () {
      SpotBundle aged(Duration age) => SpotBundle(
            xauUsd: d('2600'),
            xagUsd: d('31'),
            usdEgp: d('50'),
            fxToEgp: const {},
            capturedAt: DateTime(2026, 1, 1, 12).subtract(age),
            stamp: SourceStamp.demo,
          );
      final now = DateTime(2026, 1, 1, 12);
      expect(
          deriver.derive(aged(const Duration(minutes: 10)), now: now)['GOLD_21']!.stale,
          StaleLevel.fresh);
      expect(
          deriver.derive(aged(const Duration(hours: 2)), now: now)['GOLD_21']!.stale,
          StaleLevel.stale);
      final outdated =
          deriver.derive(aged(const Duration(hours: 7)), now: now)['GOLD_21']!;
      expect(outdated.stale, StaleLevel.outdated);
      expect(outdated.hidesTradeLines, isTrue);
    });
  });

  group('محرك المحفظة — 11.1', () {
    const engine = PortfolioEngine();

    test('مثال 6: ربح وخسارة المحفظة', () {
      final cost = engine.holdingCost(grams: d('10'), unitCostEgpPerGram: d('4000'));
      expect(cost, d('40000'));
      final value = engine.estimatedValue(grams: d('10'), scrapSellEgpPerGram: d('4095'));
      expect(value, d('40950'));
      final pnl = engine.pnl(estimatedValue: value, cost: cost);
      expect(pnl, d('950'));
      expectClose(engine.pnlPct(pnl: pnl, cost: cost)!, '2.375');

      final costWithMaking = engine.holdingCost(
          grams: d('10'), unitCostEgpPerGram: d('4000'), makingPaidEgp: d('500'));
      expect(costWithMaking, d('40500'));
      expect(engine.pnl(estimatedValue: value, cost: costWithMaking), d('450'));
    });

    test('مثال 7: متوسط تكلفة مرجح بالوزن', () {
      final avg = engine.weightedAvgCost([
        (grams: d('5'), unitCostEgpPerGram: d('4000')),
        (grams: d('5'), unitCostEgpPerGram: d('4200')),
      ]);
      expect(avg, d('4100'));
    });

    test('بلا تكلفة مسجلة: النسبة «—»', () {
      expect(engine.pnlPct(pnl: d('5'), cost: Decimal.zero), isNull);
    });
  });

  group('حاسبة المشغولات — 11.4', () {
    const engine = JewelryEngine();
    final raw = d('3657.13');
    final scrap = d('3583.99');

    test('مثال 4: فاتورة دبلة كاملة', () {
      final inv = engine.invoice(
        weightGrams: d('4'),
        rawGramPriceEgp: raw,
        makingMode: MakingMode.perGram,
        makingValue: d('200'),
        vatPct: d('14'),
        scrapSellGramPriceEgp: scrap,
      );
      expectClose(inv.rawGoldEgp, '14628.52');
      expect(inv.makingEgp, d('800'));
      expectClose(inv.vatEgp, '112');
      expectClose(inv.buyTotalEgp, '15540.52');
      expectClose(inv.scrapSellEgp!, '14335.96');
      expectClose(inv.lossVsInvoiceEgp!, '1204.56');
    });

    test('مثال 5: مصنعية بالنسبة المئوية', () {
      final inv = engine.invoice(
        weightGrams: d('4'),
        rawGramPriceEgp: raw,
        makingMode: MakingMode.percent,
        makingValue: d('5'),
        vatPct: d('14'),
      );
      expectClose(inv.makingEgp, '731.43');
      expectClose(inv.vatEgp, '102.40');
      expectClose(inv.buyTotalEgp, '15462.35');
    });

    test('إخفاء سعر البيع بالقِدم يخفي البيع والخسارة (7.7)', () {
      final inv = engine.invoice(
        weightGrams: d('4'),
        rawGramPriceEgp: raw,
        makingMode: MakingMode.perGram,
        makingValue: d('200'),
        vatPct: d('14'),
      );
      expect(inv.scrapSellEgp, isNull);
      expect(inv.lossVsInvoiceEgp, isNull);
    });

    test('مقارنة العيارات: إبراز الأغلى والأرخص (11.5)', () {
      final rows = compareKarats(
        weightGrams: d('4'),
        rawGramPriceByKarat: {
          24: d('4179.58'),
          21: d('3657.13'),
          18: d('3134.69'),
          14: d('2438.09'),
        },
      );
      expect(rows.length, 4);
      expect(rows.firstWhere((r) => r.karat == 24).isPriciest, isTrue);
      expect(rows.firstWhere((r) => r.karat == 14).isCheapest, isTrue);
      expectClose(rows.firstWhere((r) => r.karat == 21).valueEgp, '14628.52');
    });
  });

  group('محرك الزكاة — 11.3 (نصاب 85جم خالص عيار 24)', () {
    final engine = ZakatEngine();
    final prices24 = {24: d('4179.58'), 21: d('3657.13'), 18: d('3134.69'), 14: d('2438.09')};
    final silverPrices = {999: d('49.83'), 925: d('46.10'), 800: d('39.86')};

    test('مثال 8: 100 جرام عيار 21 فوق النصاب', () {
      final r = engine.compute(
        ZakatInputs(goldGramsByKarat: {21: d('100')}),
        gold24GramPriceEgp: d('4179.58'),
        goldGramPriceByKarat: prices24,
        silverGramPriceByPurity: silverPrices,
      );
      expect(r.gold.pureGrams, d('87.5'));
      expect(r.gold.reached, isTrue);
      expectClose(r.gold.valueEgp, '365713');
      expectClose(r.dueEgp, '9142.83');
      expect(r.reached, isTrue);
    });

    test('مثال 9: 50 جرام عيار 21 تحت النصاب', () {
      final r = engine.compute(
        ZakatInputs(goldGramsByKarat: {21: d('50')}),
        gold24GramPriceEgp: d('4179.58'),
        goldGramPriceByKarat: prices24,
        silverGramPriceByPurity: silverPrices,
      );
      expect(r.gold.pureGrams, d('43.75'));
      expect(r.gold.reached, isFalse);
      expect(r.dueEgp, Decimal.zero);
      expect(r.reached, isFalse);
    });

    test('مثال 10: فضة 925 حول النصاب', () {
      final below = engine.compute(
        ZakatInputs(silverGramsByPurity: {925: d('600')}),
        gold24GramPriceEgp: d('4179.58'),
        goldGramPriceByKarat: prices24,
        silverGramPriceByPurity: silverPrices,
      );
      expect(below.silver.pureGrams, d('555'));
      expect(below.silver.reached, isFalse);

      final above = engine.compute(
        ZakatInputs(silverGramsByPurity: {925: d('700')}),
        gold24GramPriceEgp: d('4179.58'),
        goldGramPriceByKarat: prices24,
        silverGramPriceByPurity: silverPrices,
      );
      expect(above.silver.pureGrams, d('647.5'));
      expect(above.silver.reached, isTrue);
      expectClose(above.dueEgp, (d('700') * d('46.10') * d('0.025')).toString(),
          tolerance: '0.01');
    });

    test('نقد فقط: نصابه قيمة نصاب الذهب بسعر السوق', () {
      final nisabValue = d('85') * d('4179.58');
      final below = engine.compute(
        ZakatInputs(cashEgp: nisabValue - d('1')),
        gold24GramPriceEgp: d('4179.58'),
        goldGramPriceByKarat: prices24,
        silverGramPriceByPurity: silverPrices,
      );
      expect(below.cashReached, isFalse);
      final above = engine.compute(
        ZakatInputs(cashEgp: nisabValue),
        gold24GramPriceEgp: d('4179.58'),
        goldGramPriceByKarat: prices24,
        silverGramPriceByPurity: silverPrices,
      );
      expect(above.cashReached, isTrue);
      expectClose(above.dueEgp, (nisabValue * d('0.025')).toString(), tolerance: '0.01');
    });

    test('ضم الذهب والنقد: ذهب تحت النصاب + نقد يكمل قيمة 85 جرام ذهب → 2.5٪ على الكل', () {
      // عينة المالك: ذهب 381,500 + نقد 50,000 = 431,500 والنقد لا يُستبعد.
      final r = engine.compute(
        ZakatInputs(goldGramsByKarat: {24: d('76')}, cashEgp: d('50000')),
        gold24GramPriceEgp: d('5000'),
        goldGramPriceByKarat: {24: d('5019.7368421052631578947368421'), 21: d('4000'), 18: d('3500'), 14: d('2700')},
        silverGramPriceByPurity: silverPrices,
      );
      expect(r.gold.reached, isFalse);
      expect(r.cashReached, isFalse);
      expectClose(r.zakatableEgp, '431500', tolerance: '0.01');
      expectClose(r.dueEgp, '10787.5', tolerance: '0.01');
      expect(r.reached, isTrue);
      expect(r.excludedEgp, Decimal.zero);
      expect(r.hasExcludedWealthNote, isFalse);
    });

    test('نقد دون النصاب مع ذهب لا يبلغ الوعاء كله: لا زكاة ولا استبعاد صامت', () {
      final r = engine.compute(
        ZakatInputs(goldGramsByKarat: {24: d('10')}, cashEgp: d('20000')),
        gold24GramPriceEgp: d('5000'),
        goldGramPriceByKarat: {24: d('5000'), 21: d('4375'), 18: d('3750'), 14: d('2917')},
        silverGramPriceByPurity: silverPrices,
      );
      expect(r.reached, isFalse);
      expect(r.zakatableEgp, Decimal.zero);
      expect(r.dueEgp, Decimal.zero);
      expect(r.hasExcludedWealthNote, isFalse);
    });

    test('ذهب فوق النصاب بوزنه + نقد صغير: الزكاة على الذهب والنقد معًا', () {
      final r = engine.compute(
        ZakatInputs(goldGramsByKarat: {24: d('100')}, cashEgp: d('1000')),
        gold24GramPriceEgp: d('5000'),
        goldGramPriceByKarat: {24: d('5000'), 21: d('4375'), 18: d('3750'), 14: d('2917')},
        silverGramPriceByPurity: silverPrices,
      );
      expect(r.zakatableEgp, d('501000'));
      expectClose(r.dueEgp, '12525', tolerance: '0.01');
    });

    test('فضة وحدها تبقى بقاعدة 595 جرامًا، ولا تُضم وحدها لبلوغ نصاب الذهب', () {
      final r = engine.compute(
        ZakatInputs(silverGramsByPurity: {999: d('500')}),
        gold24GramPriceEgp: d('5000'),
        goldGramPriceByKarat: {24: d('5000'), 21: d('4375'), 18: d('3750'), 14: d('2917')},
        silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')},
      );
      expect(r.silver.reached, isFalse);
      expect(r.reached, isFalse);
      expect(r.hasExcludedWealthNote, isFalse);
    });

    test('فضة وحدها دون 595 جم حتى لو قيمتها فوق قيمة 85 جم ذهب: دون النصاب لا قيد المراجعة', () {
      final r = engine.compute(
        ZakatInputs(silverGramsByPurity: {999: d('500')}),
        gold24GramPriceEgp: d('10'), // سعر ذهب مصطنع منخفض ليتجاوز مجموع الفضة قيمة النصاب
        goldGramPriceByKarat: {24: d('10'), 21: d('9'), 18: d('8'), 14: d('6')},
        silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')},
      );
      expect(r.totalWealthEgp >= r.nisabValueEgp, isTrue);
      expect(r.silver.reached, isFalse);
      expect(r.reached, isFalse);
      expect(r.hasExcludedWealthNote, isFalse);
    });

    test('فضة بلغت نصابها + ذهب ونقد بلغ وعاؤهما: كلاهما خاضع بلا خلاف', () {
      final r = engine.compute(
        ZakatInputs(
          goldGramsByKarat: {24: d('50')},
          silverGramsByPurity: {999: d('600')},
          cashEgp: d('200000'),
        ),
        gold24GramPriceEgp: d('5000'),
        goldGramPriceByKarat: {24: d('5000'), 21: d('4375'), 18: d('3750'), 14: d('2917')},
        silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')},
      );
      expect(r.zakatableEgp, d('450000') + d('30000'));
      expect(r.hasExcludedWealthNote, isFalse);
    });

    test('فضة لم تبلغ نصابها مع وعاء بلغ: تُعلَّق للمراجعة ولا يُعرض رقم نهائي', () {
      final r = engine.compute(
        ZakatInputs(goldGramsByKarat: {24: d('100')}, silverGramsByPurity: {999: d('100')}),
        gold24GramPriceEgp: d('5000'),
        goldGramPriceByKarat: {24: d('5000'), 21: d('4375'), 18: d('3750'), 14: d('2917')},
        silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')},
      );
      expect(r.excludedEgp, d('5000'));
      expect(r.hasExcludedWealthNote, isTrue);
    });
  });

  group('محرك التنبيهات — 11.2 و19.2', () {
    const engine = AlertEngine();
    final now = DateTime(2026, 1, 1, 12);
    final board = PriceDeriver(PricingConfig.defaults).derive(
      SpotBundle(
        xauUsd: d('2600'),
        xagUsd: d('31'),
        usdEgp: d('50'),
        fxToEgp: const {},
        capturedAt: now,
        stamp: SourceStamp.demo,
      ),
      now: now,
    );

    test('مثال 11: إطلاق تنبيه حد والتهدئة', () {
      final rule = AlertRule(
        id: 'a1',
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        direction: AlertDirection.below,
        thresholdEgp: d('3600'),
      );
      // الخام ≈3657 فوق 3600: لا إطلاق
      expect(engine.evaluate(rule, board, now: now).fired, isFalse);

      final lowBoard = PriceDeriver(PricingConfig.defaults).derive(
        SpotBundle(
          xauUsd: d('2240'), // يعطي خام عيار 21 نحو 3150
          xagUsd: d('31'),
          usdEgp: d('50'),
          fxToEgp: const {},
          capturedAt: now,
          stamp: SourceStamp.demo,
        ),
        now: now,
      );
      expect(engine.evaluate(rule, lowBoard, now: now).fired, isTrue);

      // تهدئة 60 دقيقة: إطلاق قبل 20 دقيقة يمنع
      final cooling = AlertRule(
        id: 'a1',
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        direction: AlertDirection.below,
        thresholdEgp: d('3600'),
        lastTriggeredAt: now.subtract(const Duration(minutes: 20)),
      );
      final r = engine.evaluate(cooling, lowBoard, now: now);
      expect(r.fired, isFalse);
      expect(r.reason, 'cooldown');
    });

    test('مثال 13: تنبيه نسبة تغير', () {
      final rule = AlertRule(
        id: 'a2',
        assetCode: 'GOLD_21',
        kind: AlertKind.changePct,
        changePct: d('2'),
      );
      final raw = board['GOLD_21']!.rawEgpPerGram!;
      // إغلاق مرجعي يجعل التغير +0.88%: لا إطلاق
      final prev1 = (raw / d('1.0088')).toDecimal(scaleOnInfinitePrecision: 28);
      expect(
          engine.evaluate(rule, board, prevCloseEgp: prev1, now: now).fired, isFalse);
      // إغلاق يجعل التغير +2.117%: إطلاق
      final prev2 = (raw / d('1.02117')).toDecimal(scaleOnInfinitePrecision: 28);
      expect(engine.evaluate(rule, board, prevCloseEgp: prev2, now: now).fired, isTrue);
    });

    test('مثال 14: بلا مرجع = لا إطلاق', () {
      final rule = AlertRule(
        id: 'a3',
        assetCode: 'GOLD_21',
        kind: AlertKind.changePct,
        changePct: d('2'),
      );
      final r = engine.evaluate(rule, board, now: now);
      expect(r.fired, isFalse);
      expect(r.reason, 'reference-missing');
    });

    test('يتوقف عند القِدم الشديد (9.9)', () {
      final oldBoard = PriceDeriver(PricingConfig.defaults).derive(
        SpotBundle(
          xauUsd: d('2240'),
          xagUsd: d('31'),
          usdEgp: d('50'),
          fxToEgp: const {},
          capturedAt: now.subtract(const Duration(hours: 7)),
          stamp: SourceStamp.demo,
        ),
        now: now,
      );
      final rule = AlertRule(
        id: 'a4',
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        direction: AlertDirection.below,
        thresholdEgp: d('3600'),
      );
      final r = engine.evaluate(rule, oldBoard, now: now);
      expect(r.fired, isFalse);
      expect(r.reason, 'outdated');
    });
  });

  group('هدف الادخار — 19.3 (مثال 15)', () {
    const engine = GoalEngine();
    test('تقدم واكتمال', () {
      final p1 = engine.progress(targetGrams: d('50'), currentGrams: d('41'));
      expect(p1.progressPct, d('82'));
      expect(p1.remainingGrams, d('9'));
      expect(p1.completed, isFalse);

      final p2 = engine.progress(targetGrams: d('50'), currentGrams: d('51'));
      expect(p2.completed, isTrue);
      expect(p2.remainingGrams, Decimal.zero);
      expect(p2.progressPct, d('100'));
    });
  });

  group('دفتر البيع الفعلي — 19.7', () {
    const engine = SaleEngine();
    test('بيع جزئي يخصم ويحسب الربح المحقق', () {
      final s = engine.sell(
        holdingGrams: d('10'),
        unitCostEgpPerGram: d('4000'),
        soldGrams: d('4'),
        grossEgp: d('17000'),
      );
      expect(s.costBasisEgp, d('16000'));
      expect(s.realizedProfitEgp, d('1000'));
      expect(s.remainingGrams, d('6'));
      expect(s.closesHolding, isFalse);
    });

    test('بيع كلي يغلق القطعة', () {
      final s = engine.sell(
        holdingGrams: d('10'),
        unitCostEgpPerGram: d('4000'),
        soldGrams: d('10'),
        grossEgp: d('42000'),
        feesEgp: d('100'),
      );
      expect(s.closesHolding, isTrue);
      expect(s.realizedProfitEgp, d('1900'));
    });

    test('كمية بيع غير صالحة تُرفض', () {
      expect(
        () => engine.sell(
          holdingGrams: d('10'),
          unitCostEgpPerGram: d('4000'),
          soldGrams: d('11'),
          grossEgp: d('1'),
        ),
        throwsArgumentError,
      );
    });
  });

  group('بوابة الأرقام الحديدية — 9.11', () {
    test('ترفض العلمية والسالب والحروف', () {
      expect(parsePositiveDecimal('1e9'), isNull);
      expect(parsePositiveDecimal('-5'), isNull);
      expect(parsePositiveDecimal('abc'), isNull);
      expect(parsePositiveDecimal(''), isNull);
      expect(parsePositiveDecimal('1.2.3'), isNull);
    });

    test('تقبل العادي والعربي وتحترم السقوف', () {
      expect(parsePositiveDecimal('12.5'), d('12.5'));
      expect(parsePositiveDecimal('٤٢.٥'), d('42.5'));
      expect(parsePositiveDecimal('12.1234567', maxScale: 6), isNull);
      expect(parsePositiveDecimal('101', max: d('100')), isNull);
      expect(parsePositiveDecimal('100', max: d('100')), d('100'));
      expect(parsePositiveDecimal('0.5'), d('0.5'));
    });
  });
}
