import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';

Decimal d(String s) => Decimal.parse(s);

/// مطابقة معادلة التسعير بمرجع المالك: لقطة GCT في 1 ديسمبر 2026، 19:16 بتوقيت القاهرة.
/// أرقام اللقطة (شراء/بيع بالجنيه): عيار 24 ‏6551.81/6531.81، عيار 21 ‏5732.84/5712.84،
/// عيار 18 ‏4913.86/4893.86، عيار 14 ‏3821.89/3801.89، الجنيه الذهب 45956.64/45702.72،
/// الأونصة 3610.98 دولار، سعر الدولار المعروض 53.94.
/// ملاحظات البنية المستخرجة من اللقطة:
/// - العيارات نسبة ثابتة من عيار 24 بدقة (×0.875 و×0.75 و×7÷12)، فالمعادلة الضربية صحيحة.
/// - فرق الشراء−البيع ثابت 20 جنيهًا في كل العيارات.
/// - الجنيه شراء = 8 × شراء عيار 21 + ~94 (سك)، وبيع = 8 × بيع عيار 21 بالضبط.
/// - السعر الفعلي للدولار في الذهب عندهم ≈ 56.43، أعلى ~4.6% من المعروض (53.94).
/// مدخلات التطبيق الحية وقت القياس: الأونصة 3607.139893 (gold-api، ‏17:12 UTC)
/// والدولار 54.425 (Frankfurter، مرجعي يومي 1 ديسمبر). فرق اللقطة بين المصدرين
/// (~0.1%) تمتصه العلامة «تقديري» وعلاوة الدولار.
void main() {
  SpotBundle spot() => SpotBundle(
        xauUsd: d('3607.139893'),
        xagUsd: d('43.169498'),
        usdEgp: d('54.425'),
        fxToEgp: {
          'EUR': d('59.372'),
          'SAR': d('14.5133'),
          'GBP': d('71.137'),
          'AED': d('14.820'),
          'KWD': d('175.11'),
        },
        capturedAt: DateTime.utc(2026, 12, 1, 17, 12),
        stamp: SourceStamp.global,
        fxAsOf: DateTime.utc(2026, 12, 1),
      );

  void near(Decimal? actual, String market, String tolerance, String what) {
    final diff = (actual! - d(market)).abs();
    expect(diff <= d(tolerance), isTrue, reason: '$what: app $actual vs GCT $market');
  }

  group('مطابقة GCT 2026-12-01 19:16 القاهرة', () {
    test('الإعداد المدمج الحالي يطابق أرقام GCT', () {
      final board = PriceDeriver(PricingConfig.dealerEstimate).derive(spot());
      final q24 = board.quotes['GOLD_24']!;
      final q21 = board.quotes['GOLD_21']!;
      final q18 = board.quotes['GOLD_18']!;
      final q14 = board.quotes['GOLD_14']!;
      final pound = board.quotes['GOLD_POUND']!;

      near(q24.buyEgp, '6551.81', '0.75', '24k buy');
      near(q24.sellEgp, '6531.81', '0.75', '24k sell');
      near(q21.buyEgp, '5732.84', '0.75', '21k buy');
      near(q21.sellEgp, '5712.84', '0.75', '21k sell');
      near(q18.buyEgp, '4913.86', '0.75', '18k buy');
      near(q18.sellEgp, '4893.86', '0.75', '18k sell');
      near(q14.buyEgp, '3821.89', '0.75', '14k buy');
      near(q14.sellEgp, '3801.89', '0.75', '14k sell');
      near(pound.buyEgp, '45956.64', '5', 'pound buy');
      near(pound.sellEgp, '45702.72', '5', 'pound sell');

      // بنية السوق: عيار 21 = 21/24 من عيار 24 بدقة، والفرق الثابت 20 في كل عيار.
      expect(q21.rawEgpPerGram, q24.rawEgpPerGram! * d('0.875'));
      expect(q24.buyEgp! - q24.sellEgp!, d('20'));
      expect(q21.buyEgp! - q21.sellEgp!, d('20'));
    });

    test('الإعداد القديم (3.2% و0.9975 و45.36) كان بعيدًا — سبب إعادة الضبط', () {
      final old = PricingConfig(
        fxPremiumPct: d('3.2'),
        goldSpreadEgpPerGram: d('20'),
        poundFactor: d('0.9975'),
        poundSpreadEgp: d('45.36'),
      );
      final board = PriceDeriver(old).derive(spot());
      final q24 = board.quotes['GOLD_24']!;
      final pound = board.quotes['GOLD_POUND']!;
      // عيار 24 شراء أقل من GCT بأكثر من 30 جنيهًا (~6514 مقابل 6551.81).
      expect(d('6551.81') - q24.buyEgp! > d('30'), isTrue,
          reason: 'old config should lag GCT, got ${q24.buyEgp}');
      // الجنيه شراء أقل بأكثر من 200 جنيه (~45472 مقابل 45956.64).
      expect(d('45956.64') - pound.buyEgp! > d('200'), isTrue,
          reason: 'old pound should lag GCT, got ${pound.buyEgp}');
    });
  });
}
