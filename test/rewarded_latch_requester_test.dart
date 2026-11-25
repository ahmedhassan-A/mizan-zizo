// ignore_for_file: depend_on_referenced_packages

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:mizan/src/data/rewarded_show_latch.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Composed path: REAL RewardedShowLatch driven by SDK-like events, feeding the
/// REAL requester credit path (no fake onEarned callback).
class _LatchGateway implements RewardedAdGateway {
  _LatchGateway(this.cleanup);
  final Duration cleanup;
  RewardedShowLatch? latch;
  int disposed = 0;
  @override
  Future<PreparedRewardedAd?> prepare() async => _Ad(this);
}

class _Ad implements PreparedRewardedAd {
  _Ad(this.g);
  final _LatchGateway g;
  @override
  Future<RewardedAdOutcome> show({required void Function() onEarned}) {
    final l = RewardedShowLatch(
      onEarned: onEarned,
      disposeAd: () => g.disposed++,
      deferredDispose: g.cleanup,
    );
    g.latch = l;
    return l.outcome;
  }

  @override
  void dispose() => g.disposed++;
}

void main() {
  final t0 = DateTime(2026, 11, 25, 12, 0);
  setUp(() {
    mizanClock = () => t0;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(() => mizanClock = DateTime.now);
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 60));

  Future<ProviderContainer> boot(_LatchGateway g) async {
    final c = ProviderContainer(
      overrides: [rewardedAdGatewayProvider.overrideWithValue(g)],
    );
    addTearDown(c.dispose);
    c.listen(compareUnlockEndsAtProvider, (_, _) {});
    c.read(freshnessClockProvider.notifier).touch();
    await tick();
    return c;
  }

  test(
    'earned then dismissed (documented order): unlocked, disposed once',
    () async {
      final g = _LatchGateway(const Duration(minutes: 15));
      final c = await boot(g);
      final f = c.read(rewardedCompareRequesterProvider).request();
      await tick();
      g.latch!
        ..onUserEarned()
        ..onDismissed();
      expect(await f, RewardedAdOutcome.earned);
      expect(c.read(compareUnlockProvider), isTrue);
      expect(g.disposed, 1);
    },
  );

  test(
    'dismissed first, earned later (within cleanup): still credited once',
    () async {
      final g = _LatchGateway(const Duration(minutes: 15));
      final c = await boot(g);
      final f = c.read(rewardedCompareRequesterProvider).request();
      await tick();
      g.latch!.onDismissed();
      expect(await f, RewardedAdOutcome.dismissed);
      expect(c.read(compareUnlockProvider), isFalse);
      g.latch!.onUserEarned();
      await tick();
      expect(c.read(compareUnlockProvider), isTrue);
      expect(g.disposed, 1);
    },
  );

  test('dismissed and cleanup elapsed: no credit, ad disposed', () async {
    final g = _LatchGateway(const Duration(milliseconds: 20));
    final c = await boot(g);
    final f = c.read(rewardedCompareRequesterProvider).request();
    await tick();
    g.latch!.onDismissed();
    await f;
    await tick();
    expect(c.read(compareUnlockProvider), isFalse);
    expect(g.disposed, 1);
  });

  test('failed to show: failed, no credit, disposed at once', () async {
    final g = _LatchGateway(const Duration(minutes: 15));
    final c = await boot(g);
    final f = c.read(rewardedCompareRequesterProvider).request();
    await tick();
    g.latch!.onFailedToShow();
    expect(await f, RewardedAdOutcome.failed);
    expect(c.read(compareUnlockProvider), isFalse);
    expect(g.disposed, 1);
  });
}
