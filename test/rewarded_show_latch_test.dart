import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:mizan/src/data/rewarded_show_latch.dart';

void main() {
  late int earned, disposed;
  setUp(() {
    earned = 0;
    disposed = 0;
  });
  RewardedShowLatch make({Duration d = const Duration(milliseconds: 40)}) =>
      RewardedShowLatch(
        onEarned: () => earned++,
        disposeAd: () => disposed++,
        deferredDispose: d,
      );
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 80));

  test(
    'official order (earned, then dismissed): earned once, disposed at dismiss',
    () async {
      final l = make()
        ..onUserEarned()
        ..onDismissed();
      expect(await l.outcome, RewardedAdOutcome.earned);
      expect(earned, 1);
      expect(disposed, 1);
    },
  );
  test('earned fires while the ad is on screen: outcome completes earned at once, not disposed yet', () async {
    final l = make()..onUserEarned();
    expect(await l.outcome, RewardedAdOutcome.earned);
    expect(disposed, 0);
  });
  test('duplicate earned events call onEarned once', () async {
    make()
      ..onUserEarned()
      ..onUserEarned();
    expect(earned, 1);
  });
  test('dismissed with no earned: UI says dismissed AT ONCE, ad kept alive (not disposed yet)', () async {
    final l = make(d: const Duration(seconds: 5))..onDismissed();
    expect(await l.outcome, RewardedAdOutcome.dismissed);
    expect(disposed, 0);
  });
  test('REVERSED order: earned after dismissed still calls onEarned and then disposes (no grace window)', () async {
    final l = make(d: const Duration(seconds: 5))..onDismissed();
    expect(await l.outcome, RewardedAdOutcome.dismissed);
    await tick();
    l.onUserEarned();
    expect(earned, 1, reason: 'reward is not dropped by any timer');
    expect(disposed, 1);
  });
  test(
    'dismissed with no earned: cleanup dispose after the deferral',
    () async {
      make().onDismissed();
      await tick();
      expect(disposed, 1);
      expect(earned, 0);
    },
  );
  test('failed to show: failed, disposed at once, no reward', () async {
    final l = make()..onFailedToShow();
    expect(await l.outcome, RewardedAdOutcome.failed);
    expect(disposed, 1);
    expect(earned, 0);
  });
  test(
    'no event at all stays pending (the requester cap handles it)',
    () async {
      final l = make();
      var done = false;
      l.outcome.then((_) => done = true);
      await tick();
      expect(done, isFalse);
    },
  );
}
