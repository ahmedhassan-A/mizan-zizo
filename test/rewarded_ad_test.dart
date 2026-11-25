import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/interstitial_policy.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/rewarded_ad.dart';

import 'support/fake_rewarded_gateway.dart';

void main() {
  final t0 = DateTime(2026, 11, 25, 12, 0);
  setUp(() => mizanClock = () => t0);
  tearDown(() => mizanClock = DateTime.now);

  ProviderContainer make(RewardedAdGateway g) {
    final c = ProviderContainer(
      overrides: [rewardedAdGatewayProvider.overrideWithValue(g)],
    );
    addTearDown(c.dispose);
    c.read(freshnessClockProvider.notifier).touch();
    return c;
  }

  group('rewarded compare', () {
    test('default gateway: unavailable, nothing granted', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.unavailable,
      );
      expect(c.read(compareUnlockEndsAtProvider), isNull);
      expect(c.read(compareUnlockProvider), isFalse);
    });

    test('earned: unlocks for exactly 12 hours', () async {
      final c = make(outcomeGateway(RewardedAdOutcome.earned));
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.earned,
      );
      expect(
        c.read(compareUnlockEndsAtProvider),
        t0.add(const Duration(hours: 12)),
      );
      expect(c.read(compareUnlockProvider), isTrue);
    });

    for (final o in [RewardedAdOutcome.dismissed, RewardedAdOutcome.failed]) {
      test('$o: no unlock', () async {
        final c = make(outcomeGateway(o));
        expect(await c.read(rewardedCompareRequesterProvider).request(), o);
        expect(c.read(compareUnlockEndsAtProvider), isNull);
        expect(c.read(compareUnlockProvider), isFalse);
      });
    }

    test('show throws: failed, no unlock', () async {
      final c = make(FakeRewardedGateway(() => throw StateError('sdk')));
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.failed,
      );
      expect(c.read(compareUnlockProvider), isFalse);
    });

    test('load throws: failed, no unlock, nothing shown', () async {
      final g = FakeRewardedGateway(
        () async => RewardedAdOutcome.earned,
        loadRun: () => throw StateError('load'),
      );
      final c = make(g);
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.failed,
      );
      expect(g.shows, 0);
      expect(c.read(compareUnlockProvider), isFalse);
    });

    test('already open: no ad shown, no extension', () async {
      final g = outcomeGateway(RewardedAdOutcome.earned);
      final c = make(g);
      await c.read(rewardedCompareRequesterProvider).request();
      mizanClock = () => t0.add(const Duration(hours: 1));
      c.read(freshnessClockProvider.notifier).touch();
      expect(await c.read(rewardedCompareRequesterProvider).request(), isNull);
      expect(g.prepares, 1);
      expect(
        c.read(compareUnlockEndsAtProvider),
        t0.add(const Duration(hours: 12)),
      );
    });

    test('double tap while an ad is showing: one ad, one grant', () async {
      final hold = Completer<RewardedAdOutcome>();
      final g = FakeRewardedGateway(() => hold.future);
      final c = make(g);
      final r = c.read(rewardedCompareRequesterProvider);
      final first = r.request();
      await Future<void>.delayed(Duration.zero);
      expect(await r.request(), isNull);
      hold.complete(RewardedAdOutcome.earned);
      expect(await first, RewardedAdOutcome.earned);
      expect(g.prepares, 1);
      expect(g.shows, 1);
    });

    test('after expiry it locks again and can be requested again', () async {
      final g = outcomeGateway(RewardedAdOutcome.earned);
      final c = make(g);
      await c.read(rewardedCompareRequesterProvider).request();
      mizanClock = () => t0.add(const Duration(hours: 12));
      c.read(freshnessClockProvider.notifier).touch();
      expect(c.read(compareUnlockProvider), isFalse);
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.earned,
      );
      expect(g.prepares, 2);
    });
  });

  group('phase-split timeouts', () {
    ProviderContainer makeT(
      RewardedAdGateway g, {
      Duration load = const Duration(milliseconds: 50),
      Duration cap = const Duration(milliseconds: 400),
    }) {
      final c = ProviderContainer(
        overrides: [
          rewardedAdGatewayProvider.overrideWithValue(g),
          rewardedAdLoadTimeoutProvider.overrideWithValue(load),
          rewardedAdShowCapProvider.overrideWithValue(cap),
        ],
      );
      addTearDown(c.dispose);
      c.read(freshnessClockProvider.notifier).touch();
      return c;
    }

    test(
      'load hangs: failed, then a late-arriving ad is disposed, never shown',
      () async {
        final late = Completer<void>();
        final g = FakeRewardedGateway(
          () async => RewardedAdOutcome.earned,
          loadRun: () => late.future,
        );
        final c = makeT(g);
        final r = c.read(rewardedCompareRequesterProvider);
        expect(await r.request(), RewardedAdOutcome.failed);
        late.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(g.shows, 0);
        expect(g.disposed, 1);
        expect(c.read(compareUnlockProvider), isFalse);
        // The button is usable again.
        g.loadRun = null;
        expect(await r.request(), RewardedAdOutcome.earned);
      },
    );

    test('a slow load inside the load timeout still works', () async {
      final g = FakeRewardedGateway(
        () async => RewardedAdOutcome.earned,
        loadRun: () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      final c = makeT(g);
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.earned,
      );
    });

    test('a long legitimate ad (much longer than the load timeout) that earns is credited', () async {
      final g = FakeRewardedGateway(() async {
        await Future<void>.delayed(
          const Duration(milliseconds: 200),
        ); // 4x the 50 ms load timeout
        return RewardedAdOutcome.earned;
      });
      final c = makeT(g);
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.earned,
      );
      expect(c.read(compareUnlockProvider), isTrue);
    });

    test('show reports nothing until after the cap: button freed (failed), late earned credits ONCE', () async {
      final hold = Completer<RewardedAdOutcome>();
      final g = FakeRewardedGateway(() => hold.future);
      final c = makeT(g, cap: const Duration(milliseconds: 80));
      final r = c.read(rewardedCompareRequesterProvider);
      expect(await r.request(), RewardedAdOutcome.failed);
      expect(c.read(compareUnlockProvider), isFalse);
      hold.complete(RewardedAdOutcome.earned);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(
        c.read(compareUnlockProvider),
        isTrue,
        reason: 'genuine earned is not forfeited',
      );
      expect(
        c.read(compareUnlockEndsAtProvider),
        t0.add(const Duration(hours: 12)),
      );
    });

    test(
      'late earned while a newer request already unlocked: no double extension',
      () async {
        final hold = Completer<RewardedAdOutcome>();
        final g = FakeRewardedGateway(() => hold.future);
        final c = makeT(g, cap: const Duration(milliseconds: 80));
        final r = c.read(rewardedCompareRequesterProvider);
        expect(await r.request(), RewardedAdOutcome.failed);
        g.showRun = () async => RewardedAdOutcome.earned;
        expect(await r.request(), RewardedAdOutcome.earned);
        final first = c.read(compareUnlockEndsAtProvider)!;
        mizanClock = () => t0.add(const Duration(hours: 1));
        hold.complete(RewardedAdOutcome.earned);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(
          c.read(compareUnlockEndsAtProvider),
          first,
          reason: 'not extended a second time',
        );
      },
    );

    test('SDK earned callback fires, then the UI future reports dismissed: credited once, as earned', () async {
      late void Function() fire;
      final g = FakeRewardedGateway(() async {
        fire(); // genuine earned event while the ad is on screen
        return RewardedAdOutcome
            .dismissed; // then the close completes the UI future
      });
      final c = makeT(g);
      // capture the callback the requester handed to the ad
      g.onEarnedHook = (f) => fire = f;
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.earned,
      );
      expect(
        c.read(compareUnlockEndsAtProvider),
        t0.add(const Duration(hours: 12)),
      );
    });

    test('earned callback AFTER the UI future already reported dismissed: still credited once (no arbitrary grace)', () async {
      final g = FakeRewardedGateway(() async => RewardedAdOutcome.dismissed);
      final c = makeT(g);
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.dismissed,
      );
      expect(c.read(compareUnlockProvider), isFalse);
      g.onEarned!();
      g.onEarned!(); // duplicate callback
      expect(c.read(compareUnlockProvider), isTrue);
      expect(
        c.read(compareUnlockEndsAtProvider),
        t0.add(const Duration(hours: 12)),
      );
    });

    test('late dismissed after the cap credits nobody', () async {
      final hold = Completer<RewardedAdOutcome>();
      final c = makeT(
        FakeRewardedGateway(() => hold.future),
        cap: const Duration(milliseconds: 80),
      );
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.failed,
      );
      hold.complete(RewardedAdOutcome.dismissed);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(compareUnlockProvider), isFalse);
    });
  });

  group('interstitial policy', () {
    InterstitialPolicy p() => InterstitialPolicy(sessionStart: t0);
    test('never in data entry, zakat, restore, backup, sign-in, deletion', () {
      final later = t0.add(const Duration(hours: 1));
      for (final ctx in AdContext.values.where(
        (x) => x != AdContext.naturalBreak,
      )) {
        expect(p().canShow(later, ctx), isFalse, reason: '$ctx');
      }
      expect(p().canShow(later, AdContext.naturalBreak), isTrue);
    });
    test('not during the first minutes of a session', () {
      expect(
        p().canShow(t0.add(const Duration(minutes: 2)), AdContext.naturalBreak),
        isFalse,
      );
      expect(
        p().canShow(t0.add(const Duration(minutes: 3)), AdContext.naturalBreak),
        isTrue,
      );
    });
    test('minimum gap and per-session cap', () {
      final pol = p();
      var now = t0.add(const Duration(minutes: 5));
      pol.recordShown(now);
      expect(
        pol.canShow(
          now.add(const Duration(minutes: 9)),
          AdContext.naturalBreak,
        ),
        isFalse,
      );
      now = now.add(const Duration(minutes: 10));
      expect(pol.canShow(now, AdContext.naturalBreak), isTrue);
      pol.recordShown(now);
      now = now.add(const Duration(minutes: 10));
      pol.recordShown(now);
      now = now.add(const Duration(hours: 5));
      expect(pol.canShow(now, AdContext.naturalBreak), isFalse);
    });
  });
}
