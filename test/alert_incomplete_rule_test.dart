import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';

void main() {
  final t = DateTime.utc(2026, 11, 22, 12);
  final board = PriceDeriver(PricingConfig.defaults).derive(
    SpotBundle(
      xauUsd: Decimal.parse('2600'),
      xagUsd: Decimal.parse('31'),
      usdEgp: Decimal.parse('50'),
      fxToEgp: const {},
      capturedAt: t,
      stamp: SourceStamp.demo,
    ),
    prevCloseEgp: const <String, Decimal>{},
    now: t,
  );
  const engine = AlertEngine();

  test(
    'incomplete rules from the server are skipped as bad-rule, never thrown',
    () {
      final noLimit = AlertRule(
        id: 'x1',
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        direction: AlertDirection.above,
      );
      final noDir = AlertRule(
        id: 'x2',
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        thresholdEgp: Decimal.fromInt(1),
      );
      final noPct = AlertRule(
        id: 'x3',
        assetCode: 'GOLD_21',
        kind: AlertKind.changePct,
      );
      for (final r in [noLimit, noDir, noPct]) {
        final e = engine.evaluate(
          r,
          board,
          prevCloseEgp: Decimal.fromInt(100),
          now: t,
        );
        expect(e.fired, isFalse, reason: r.id);
        expect(e.reason, 'bad-rule', reason: r.id);
      }
    },
  );
}
