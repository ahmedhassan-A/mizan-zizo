import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/alert_evaluator.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/local_price_history.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';

SpotBundle spot(DateTime at, String xau) => SpotBundle(
      xauUsd: Decimal.parse(xau),
      xagUsd: Decimal.parse('31'),
      usdEgp: Decimal.parse('50.123'),
      fxToEgp: {'EUR': Decimal.parse('52.5')},
      capturedAt: at,
      stamp: SourceStamp.global,
    );

PriceBoard derive(SpotBundle s, {Map<String, Decimal> prev = const {}}) =>
    PriceDeriver(PricingConfig.defaults).derive(s, prevCloseEgp: prev, now: s.capturedAt);

/// إغلاق أمس من السجل المحلي يغذي نسبة التغير وتنبيه نسبة التغير (19.2).
void main() {
  final now = mizanNow().toUtc();
  final yesterday = now.subtract(const Duration(days: 1));

  test('بلا لقطة أمس: خريطة فارغة، والتغير «—» ولا إطلاق', () {
    final h = LocalPriceHistory.openAt(':memory:');
    h.record(derive(spot(now, '2600')), now: now);
    expect(h.previousCloseMap(now: now), isEmpty, reason: 'لقطة اليوم ليست إغلاق أمس');
    expect(derive(spot(now, '2600'), prev: h.previousCloseMap(now: now))['GOLD_21']!.changePct, isNull);
  });

  test('لقطة أمس تصير إغلاقًا مرجعيًّا وتُحسب منه النسبة؛ يوم أقدم من أمس لا يُستخدم', () {
    final h = LocalPriceHistory.openAt(':memory:');
    final yb = derive(spot(yesterday, '2500'));
    h.record(yb, now: yesterday);
    final prev = h.previousCloseMap(now: now);
    expect(prev['GOLD_21'], yb['GOLD_21']!.rawEgpPerGram);
    final today = derive(spot(now, '2600'), prev: prev);
    expect(today['GOLD_21']!.changePct, isNotNull);
    expect(today['GOLD_21']!.changePct!, greaterThan(Decimal.zero));

    final h2 = LocalPriceHistory.openAt(':memory:');
    final old = now.subtract(const Duration(days: 3));
    h2.record(derive(spot(old, '2500')), now: old);
    expect(h2.previousCloseMap(now: now), isEmpty, reason: 'ليس إغلاق أمس');
  });

  test('تنبيه نسبة التغير يُطلق بإغلاق أمس، وبأساس الشراء يقيس على الأساس نفسه، وبلا إغلاق لا يُطلق', () {
    final h = LocalPriceHistory.openAt(':memory:');
    h.record(derive(spot(yesterday, '2500')), now: yesterday);
    final prev = h.previousCloseMap(now: now);
    final board = derive(spot(now, '2600'), prev: prev);
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(AlertRule(id: 'raw', assetCode: 'GOLD_21', kind: AlertKind.changePct, changePct: Decimal.parse('3')));
    db.upsertRule(AlertRule(
        id: 'buy', assetCode: 'GOLD_21', kind: AlertKind.changePct, changePct: Decimal.parse('3'), basis: AlertBasis.buy));
    db.upsertRule(AlertRule(id: 'big', assetCode: 'GOLD_21', kind: AlertKind.changePct, changePct: Decimal.parse('30')));
    final ev = AlertEvaluator(db).evaluateAll(board, now: now, prevCloseRawEgp: prev);
    // +4% خام: «raw» و«buy» يطلقان معًا (الأساس نفسه، لا فرق علاوة)، و30% لا.
    expect(ev.map((e) => e.alertId).toSet(), {'raw', 'buy'});

    final db2 = AlertsDb.openAt(':memory:');
    addTearDown(db2.close);
    db2.upsertRule(AlertRule(id: 'raw', assetCode: 'GOLD_21', kind: AlertKind.changePct, changePct: Decimal.parse('3')));
    expect(AlertEvaluator(db2).evaluateAll(board, now: now), isEmpty, reason: 'غياب الإغلاق = لا إطلاق');
  });

  test('أساس الشراء: التحجيم يغيّر النتيجة فعلًا (عتبة بين التحجيم وعدمه)', () {
    final h = LocalPriceHistory.openAt(':memory:');
    h.record(derive(spot(yesterday, '2500')), now: yesterday);
    final prev = h.previousCloseMap(now: now);
    final board = PriceDeriver(PricingConfig(buyPremiumPct: Decimal.parse('2')))
        .derive(spot(now, '2600'), prevCloseEgp: prev, now: now);
    final q = board['GOLD_21']!;
    final raw = q.rawEgpPerGram!;
    final buy = q.buyEgp!;
    final p = prev['GOLD_21']!;
    double pct(Decimal a, Decimal b) => ((a / b).toDecimal(scaleOnInfinitePrecision: 20).toDouble() - 1) * 100;
    final scaled = pct(raw, p); // ما يقيسه المقيِّم بعد التحجيم
    final unscaled = pct(buy, p); // ما كان سيقيسه لو قورن الشراء بإغلاق خام
    expect((scaled - unscaled).abs(), greaterThan(0.3), reason: 'يجب أن تفرّق العتبة بين الحالتين');
    final threshold = (scaled + unscaled) / 2;
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(AlertRule(
        id: 'buy',
        assetCode: 'GOLD_21',
        kind: AlertKind.changePct,
        changePct: Decimal.parse(threshold.toStringAsFixed(3)),
        basis: AlertBasis.buy));
    final fired = AlertEvaluator(db).evaluateAll(board, now: now, prevCloseRawEgp: prev).isNotEmpty;
    expect(fired, scaled > threshold, reason: 'الإطلاق يتبع النسبة المحجّمة لا المقارنة الخام');
  });
}
