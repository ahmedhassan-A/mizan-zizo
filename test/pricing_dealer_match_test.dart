import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/pricing_remote_config.dart';

/// أسعار تاجر محلي (golden-circle.net) 27 نوفمبر 2026 الساعة 9:38 م بتوقيت القاهرة، مدخلات حية في 9:40 م:
/// أونصة 3642.05 دولار و54.693 جنيه للدولار. الاختبار يقيس القرب (تقدير) وليس التطابق.
/// معايرة 27 نوفمبر (علاوة 3.2، جنيه 0.9975 بفرق 45.36) مثبتة هنا صراحةً للقياس التاريخي؛
/// الإعداد المدمج الحالي معاير على 1 ديسمبر (انظر price_market_fit_test.dart) لأن العلاوة تتحرك.
final _nov27 = PricingConfig(
  fxPremiumPct: Decimal.parse('3.2'),
  goldSpreadEgpPerGram: Decimal.fromInt(20),
  poundFactor: Decimal.parse('0.9975'),
  poundSpreadEgp: Decimal.parse('45.36'),
);

void main() {
  final spot = SpotBundle(
    xauUsd: Decimal.parse('3642.050049'),
    xagUsd: Decimal.parse('45'),
    usdEgp: Decimal.parse('54.693'),
    fxToEgp: {},
    capturedAt: DateTime.utc(2026, 11, 27, 19, 40),
    fxAsOf: DateTime.utc(2026, 11, 27),
    stamp: SourceStamp.demo,
  );
  const site = {
    'GOLD_24': ['6611.85', '6591.85'],
    'GOLD_21': ['5785.37', '5765.37'],
    'GOLD_18': ['4958.89', '4938.89'],
    'GOLD_14': ['3856.91', '3836.91'],
    'GOLD_POUND': ['46168.32', '46122.96'],
  };

  test('the Nov 27 calibration lands within 0.3% of the Nov 27 dealer buy and sell', () {
    final board = PriceDeriver(_nov27).derive(spot);
    var seen = 0;
    for (final e in site.entries) {
      final q = board.quotes.entries.where((x) => x.key.contains(e.key) || x.key == e.key).map((x) => x.value).toList();
      if (q.isEmpty) continue;
      final buy = q.first.buyEgp!.toDouble(), sell = q.first.sellEgp!.toDouble();
      final sb = double.parse(e.value[0]), ss = double.parse(e.value[1]);
      // ignore: avoid_print
      print('${e.key} app buy ${buy.toStringAsFixed(2)} sell ${sell.toStringAsFixed(2)} | site $sb $ss | buy ${((buy / sb - 1) * 100).toStringAsFixed(3)}% sell ${((sell / ss - 1) * 100).toStringAsFixed(3)}%');
      expect((buy / sb - 1).abs(), lessThan(0.003), reason: e.key);
      expect((sell / ss - 1).abs(), lessThan(0.003), reason: e.key);
      seen++;
    }
    expect(seen, 5);
  });

  test('gold gram sell is exactly buy minus 20; pound sell is buy minus 253.92 (Dec 1 calibration); raw is unchanged by the FX premium', () {
    final board = PriceDeriver(PricingConfig.dealerEstimate).derive(spot);
    for (final k in ['GOLD_24', 'GOLD_21', 'GOLD_18', 'GOLD_14']) {
      final q = board.quotes[k]!;
      expect(q.buyEgp! - q.sellEgp!, Decimal.fromInt(20), reason: k);
    }
    final p = board.quotes['GOLD_POUND']!;
    expect(p.buyEgp! - p.sellEgp!, Decimal.parse('253.92'));
    final zero = PriceDeriver(PricingConfig(fxPremiumPct: Decimal.zero, goldSpreadEgpPerGram: Decimal.zero)).derive(spot);
    expect(board.quotes['GOLD_24']!.rawEgpPerGram, zero.quotes['GOLD_24']!.rawEgpPerGram);
  });

  test('remote config: bad or missing values fall back to defaults, never throw', () {
    final c = PricingConfigParser.fromJson({'fx_premium_pct': 99, 'gold_spread_egp': 'abc', 'pound_factor': 1.0, 'buy_premium_pct': -1});
    expect(c.fxPremiumPct, Decimal.parse('3.8'));
    expect(c.goldSpreadEgpPerGram, Decimal.fromInt(20));
    expect(c.poundFactor, Decimal.one);
    expect(c.buyPremiumPct, Decimal.zero);
    expect(PricingConfigParser.fromJsonString('not json'), isNull);
    expect(PricingConfigParser.fromJsonString('{"fx_premium_pct": 2.5}')!.fxPremiumPct, Decimal.parse('2.5'));
  });
}
