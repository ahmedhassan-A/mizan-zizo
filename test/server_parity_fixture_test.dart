import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';

/// يولّد/يتحقق من ثوابت التطابق مع دالة الخادم (supabase/functions/push-alerts).
/// بدون GEN_PARITY=1 يتحقق أن الملف المحفوظ يطابق ناتج Dart الحالي حرفيًّا.
void main() {
  test('ثوابت تطابق اشتقاق الخادم تساوي ناتج Dart الحالي', () {
    final cases = [
      ['2650.37', '31.52', '50.4321', '0', '0', '0'],
      ['4012.5', '48.91', '49.87', '1.5', '2', '0.5'],
      ['1999.99', '22.222', '51.0001', '0', '3.25', '1'],
    ];
    final out = <Map<String, dynamic>>[];
    for (final c in cases) {
      final usdEgp = Decimal.parse(c[2]);
      final per = {'EUR': '0.8613', 'SAR': '3.75', 'GBP': '0.7471', 'AED': '3.6725', 'KWD': '0.3071'};
      final spot = SpotBundle(
        xauUsd: Decimal.parse(c[0]),
        xagUsd: Decimal.parse(c[1]),
        usdEgp: usdEgp,
        fxToEgp: {for (final e in per.entries) e.key: (usdEgp / Decimal.parse(e.value)).toDecimal(scaleOnInfinitePrecision: 28)},
        capturedAt: DateTime.utc(2026, 11, 24),
        stamp: SourceStamp.global,
      );
      final cfg = PricingConfig(
        buyPremiumPct: Decimal.parse(c[3]),
        scrapDiscountPct: Decimal.parse(c[4]),
        reservePremiumPct: Decimal.parse(c[5]),
      );
      final b = PriceDeriver(cfg).derive(spot, now: DateTime.utc(2026, 11, 24));
      out.add({
        'xau': c[0], 'xag': c[1], 'usdEgp': c[2], 'perUsd': per,
        'buyPct': c[3], 'scrapPct': c[4], 'reservePct': c[5],
        'quotes': {
          for (final e in b.quotes.entries)
            e.key: {
              'raw': (e.value.rawEgpPerGram ?? e.value.rawEgp)?.toString(),
              'buy': e.value.buyEgp?.toString(),
              'sell': e.value.sellEgp?.toString(),
            }
        },
      });
    }
    final text = const JsonEncoder.withIndent(' ').convert(out);
    final f = File('supabase/functions/push-alerts/test/parity.fixture.json');
    if (Platform.environment['GEN_PARITY'] == '1') f.writeAsStringSync('$text\n');
    expect(f.readAsStringSync().trim(), text.trim());
  });
}
