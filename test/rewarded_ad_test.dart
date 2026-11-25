import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/interstitial_policy.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/rewarded_ad.dart';

class _Fake implements RewardedAdGateway {
  _Fake(this.next);
  RewardedAdOutcome Function() next;
  int calls = 0;
  Completer<RewardedAdOutcome>? hold;
  @override
  Future<RewardedAdOutcome> showRewarded() {
    calls++;
    if (hold != null) return hold!.future;
    return Future.value(next());
  }
}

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
      final c = make(_Fake(() => RewardedAdOutcome.earned));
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

    for (final o in [
      RewardedAdOutcome.dismissed,
      RewardedAdOutcome.unavailable,
      RewardedAdOutcome.failed,
    ]) {
      test('$o: no unlock', () async {
        final c = make(_Fake(() => o));
        expect(await c.read(rewardedCompareRequesterProvider).request(), o);
        expect(c.read(compareUnlockEndsAtProvider), isNull);
        expect(c.read(compareUnlockProvider), isFalse);
      });
    }

    test('gateway throws: failed, no unlock', () async {
      final c = make(_Fake(() => throw StateError('sdk')));
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.failed,
      );
      expect(c.read(compareUnlockProvider), isFalse);
    });

    test('already open: no ad shown, no extension', () async {
      final g = _Fake(() => RewardedAdOutcome.earned);
      final c = make(g);
      await c.read(rewardedCompareRequesterProvider).request();
      mizanClock = () => t0.add(const Duration(hours: 1));
      c.read(freshnessClockProvider.notifier).touch();
      expect(await c.read(rewardedCompareRequesterProvider).request(), isNull);
      expect(g.calls, 1);
      expect(
        c.read(compareUnlockEndsAtProvider),
        t0.add(const Duration(hours: 12)),
      );
    });

    test('double tap while an ad is showing: one ad, one grant', () async {
      final g = _Fake(() => RewardedAdOutcome.earned)..hold = Completer();
      final c = make(g);
      final r = c.read(rewardedCompareRequesterProvider);
      final first = r.request();
      expect(await r.request(), isNull);
      g.hold!.complete(RewardedAdOutcome.earned);
      expect(await first, RewardedAdOutcome.earned);
      expect(g.calls, 1);
    });

    test('after expiry it locks again and can be requested again', () async {
      final g = _Fake(() => RewardedAdOutcome.earned);
      final c = make(g);
      await c.read(rewardedCompareRequesterProvider).request();
      mizanClock = () => t0.add(const Duration(hours: 12));
      c.read(freshnessClockProvider.notifier).touch();
      expect(c.read(compareUnlockProvider), isFalse);
      expect(
        await c.read(rewardedCompareRequesterProvider).request(),
        RewardedAdOutcome.earned,
      );
      expect(g.calls, 2);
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
