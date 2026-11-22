import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/local_price_history.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';

SpotBundle spot({SourceStamp stamp = SourceStamp.global, DateTime? at, String xau = '2600.37'}) => SpotBundle(
      xauUsd: Decimal.parse(xau),
      xagUsd: Decimal.parse('31'),
      usdEgp: Decimal.parse('50.123'),
      fxToEgp: {'EUR': Decimal.parse('52.5')},
      capturedAt: at ?? mizanNow().toUtc(),
      stamp: stamp,
    );

PriceBoard board(SpotBundle s) => PriceDeriver(PricingConfig.defaults).derive(s, prevCloseEgp: const <String, Decimal>{});

void main() {
  test('لقطة حية طازجة تُسجَّل وتُقرأ بدقتها الكاملة وختمها', () async {
    final h = LocalPriceHistory.openAt(':memory:');
    final b = board(spot());
    expect(h.record(b), greaterThan(0));
    final d = mizanNow();
    final got = await h.priceOn('GOLD_21', d);
    expect(got, isNotNull);
    expect(got!.priceEgpPerGram, b['GOLD_21']!.rawEgpPerGram);
    expect(got.stamp, SourceStamp.global);
    final r = await h.trustedRange('GOLD_21');
    expect(r, isNotNull);
    expect(await h.priceOn('GOLD_21', d.subtract(const Duration(days: 1))), isNull);
  });

  test('التجريبي والقديم والمستقبلي البعيد لا يُسجَّل أبدًا', () async {
    final h = LocalPriceHistory.openAt(':memory:');
    expect(h.record(board(spot(stamp: SourceStamp.demo))), 0);
    expect(h.record(board(spot(at: mizanNow().toUtc().subtract(const Duration(hours: 2))))), 0, reason: 'قديم');
    expect(h.record(board(spot(at: mizanNow().toUtc().add(const Duration(minutes: 5, seconds: 1))))), 0, reason: 'مستقبلي');
    expect(await h.trustedRange('GOLD_21'), isNull);
    // ضمن الانحراف المقبول يُسجَّل.
    expect(h.record(board(spot(at: mizanNow().toUtc().add(const Duration(minutes: 5))))), greaterThan(0));
  });

  test('لقطة أحدث في اليوم تستبدل الأقدم، والأقدم لا تستبدل الأحدث', () async {
    final h = LocalPriceHistory.openAt(':memory:');
    final t0 = mizanNow().toUtc();
    h.record(board(spot(at: t0.subtract(const Duration(minutes: 10)), xau: '2600')));
    h.record(board(spot(at: t0, xau: '2700')));
    h.record(board(spot(at: t0.subtract(const Duration(minutes: 12)), xau: '2500')));
    final got = await h.priceOn('GOLD_24', t0);
    expect(got!.priceEgpPerGram, board(spot(at: t0, xau: '2700'))['GOLD_24']!.rawEgpPerGram);
  });

  test('تاريخ بلا لقطة يرجع null: لا تقريب ولا تعبئة', () async {
    final h = LocalPriceHistory.openAt(':memory:');
    h.record(board(spot()));
    expect(await h.priceOn('GOLD_21', DateTime.utc(2020, 1, 1)), isNull);
    expect(await h.priceOn('NO_SUCH', mizanNow()), isNull);
  });

  test('لوحة الأسعار تسجّل عبر المسجّل، وفشله لا يعطّل اللوحة', () async {
    final h = LocalPriceHistory.openAt(':memory:');
    final c = ProviderContainer(overrides: [
      spotProviderProvider.overrideWithValue(_Fixed(spot())),
      priceHistoryRecorderProvider.overrideWithValue(h),
    ]);
    addTearDown(c.dispose);
    final b = await c.read(priceBoardProvider.future);
    expect(await h.priceOn('GOLD_21', mizanNow()), isNotNull);
    expect(b['GOLD_21'], isNotNull);

    h.close(); // تسجيل بعد الإغلاق يرمي داخليًّا؛ اللوحة تبقى سليمة.
    final c2 = ProviderContainer(overrides: [
      spotProviderProvider.overrideWithValue(_Fixed(spot())),
      priceHistoryRecorderProvider.overrideWithValue(h),
    ]);
    addTearDown(c2.dispose);
    expect((await c2.read(priceBoardProvider.future))['GOLD_21'], isNotNull);
  });
}

class _Fixed implements SpotProvider {
  _Fixed(this.s);
  final SpotBundle s;
  @override
  Future<SpotBundle> fetch() async => s;
}
