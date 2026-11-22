import 'package:mizan/src/core/clock.dart';
import 'package:decimal/decimal.dart';

import 'models.dart';

/// واجهة المزود (10.1): ترجع سعر الذهب والفضة بالدولار والدولار بالجنيه وسلة عملات ووقت الالتقاط.
abstract class SpotProvider {
  Future<SpotBundle> fetch();
}

/// مزود حتمي للتطوير والاختبار (10.1)؛ كل أرقامه موسومة «بيانات تجريبية».
class MockProvider implements SpotProvider {
  MockProvider({DateTime? capturedAt})
      : capturedAt = capturedAt ?? mizanNow().toUtc();

  final DateTime capturedAt;

  @override
  Future<SpotBundle> fetch() async => SpotBundle(
        xauUsd: Decimal.parse('2600'),
        xagUsd: Decimal.parse('31'),
        usdEgp: Decimal.parse('50'),
        fxToEgp: {
          'EUR': Decimal.parse('52.5'),
          'SAR': Decimal.parse('13.33'),
          'GBP': Decimal.parse('63.2'),
          'AED': Decimal.parse('13.61'),
          'KWD': Decimal.parse('162.6'),
        },
        capturedAt: capturedAt,
        stamp: SourceStamp.demo,
      );
}
