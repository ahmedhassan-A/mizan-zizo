import 'package:decimal/decimal.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/pricing/derive.dart';

void main() {
  test('default config is neutral (tests/server parity); the app overrides it with the dealer estimate', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(pricingConfigProvider).fxPremiumPct, Decimal.zero);
    expect(c.read(pricingConfigProvider).goldSpreadEgpPerGram, Decimal.zero);
    final d = ProviderContainer(overrides: [pricingBaseConfigProvider.overrideWithValue(PricingConfig.dealerEstimate)]);
    addTearDown(d.dispose);
    expect(d.read(pricingConfigProvider).fxPremiumPct, Decimal.parse('3.2'));
    expect(d.read(pricingConfigProvider).goldSpreadEgpPerGram, Decimal.fromInt(20));
    expect(File('lib/main.dart').readAsStringSync(), contains('pricingBaseConfigProvider.overrideWithValue(PricingConfig.dealerEstimate)'));
  });
}
