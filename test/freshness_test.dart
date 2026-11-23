import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';

class _Counting implements SpotProvider {
  final inner = MockProvider();
  int calls = 0;
  @override
  Future<SpotBundle> fetch() {
    calls++;
    return inner.fetch();
  }
}

void main() {
  final saved = mizanClock;
  tearDown(() => mizanClock = saved);

  test('elapsed local time makes a fetched-fresh board stale, then outdated, with no new fetch', () async {
    var now = DateTime.utc(2026, 11, 22, 15, 0);
    mizanClock = () => now;
    final spot = _Counting();
    final c = ProviderContainer(overrides: [spotProviderProvider.overrideWithValue(spot)]);
    addTearDown(c.dispose);
    await c.read(priceBoardProvider.future);
    expect(c.read(freshBoardProvider).value!['GOLD_21']!.stale, StaleLevel.fresh);

    now = now.add(const Duration(minutes: 30));
    c.read(freshnessClockProvider.notifier).touch();
    expect(c.read(freshBoardProvider).value!['GOLD_21']!.stale, StaleLevel.stale);

    now = now.add(const Duration(hours: 7));
    c.read(freshnessClockProvider.notifier).touch();
    final q = c.read(freshBoardProvider).value!['GOLD_21']!;
    expect(q.stale, StaleLevel.outdated);
    expect(q.hidesTradeLines, isTrue);
    expect(c.read(freshBoardProvider).value!.isTradeable('GOLD_21'), isFalse);
    expect(spot.calls, 1, reason: 'aging is local; it must never trigger a provider request');
  });

  test('a read after resume sees real elapsed time even without a tick', () async {
    var now = DateTime.utc(2026, 11, 22, 15, 0);
    mizanClock = () => now;
    final c = ProviderContainer(overrides: [spotProviderProvider.overrideWithValue(MockProvider())]);
    addTearDown(c.dispose);
    await c.read(priceBoardProvider.future);
    now = now.add(const Duration(hours: 8));
    expect(c.read(freshBoardProvider).value!['GOLD_21']!.stale, StaleLevel.outdated);
  });

  test('withAgeAt never improves staleness', () async {
    var now = DateTime.utc(2026, 11, 22, 15, 0);
    mizanClock = () => now;
    final c = ProviderContainer(overrides: [spotProviderProvider.overrideWithValue(MockProvider())]);
    addTearDown(c.dispose);
    final b = await c.read(priceBoardProvider.future);
    final later = b.withAgeAt(now.add(const Duration(hours: 8)));
    expect(later.withAgeAt(now)['GOLD_21']!.stale, StaleLevel.outdated);
  });
}
