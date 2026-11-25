import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/ad_consent.dart';
import 'package:mizan/src/data/rewarded_ad.dart';

class _Gate implements AdConsentGate {
  _Gate(this.result, {this.throws = false});
  final bool result;
  final bool throws;
  int calls = 0;
  @override
  Future<bool> canRequestAds() async {
    calls++;
    if (throws) throw StateError('x');
    return result;
  }
}

class _Inner implements RewardedAdGateway {
  int prepares = 0;
  @override
  Future<PreparedRewardedAd?> prepare() async {
    prepares++;
    return null;
  }
}

void main() {
  test('بلا موافقة: لا تحميل إعلان', () async {
    final inner = _Inner();
    final g = ConsentGatedRewardedGateway(inner: inner, gate: _Gate(false), configured: () => true);
    expect(await g.prepare(), isNull);
    expect(inner.prepares, 0);
  });

  test('خطأ في بوابة الموافقة: فشل مغلق بلا تحميل', () async {
    final inner = _Inner();
    final g = ConsentGatedRewardedGateway(inner: inner, gate: _Gate(true, throws: true), configured: () => true);
    expect(await g.prepare(), isNull);
    expect(inner.prepares, 0);
  });

  test('بلا معرّف وحدة: لا يُسأل عن الموافقة أصلًا ولا يُحمَّل شيء', () async {
    final inner = _Inner();
    final gate = _Gate(true);
    final g = ConsentGatedRewardedGateway(inner: inner, gate: gate, configured: () => false);
    expect(await g.prepare(), isNull);
    expect(gate.calls, 0);
    expect(inner.prepares, 0);
  });

  test('موافقة ممنوحة + معرّف: يمرّ للتحميل مرة واحدة', () async {
    final inner = _Inner();
    final g = ConsentGatedRewardedGateway(inner: inner, gate: _Gate(true), configured: () => true);
    await g.prepare();
    expect(inner.prepares, 1);
  });
}
