import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:mizan/src/data/rewarded_show_latch.dart';

void main() {
  RewardedShowLatch make() =>
      RewardedShowLatch(dismissGrace: const Duration(milliseconds: 30));
  Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 60));

  test(
    'earned while the ad is still on screen completes earned at once (once)',
    () async {
      final l = make()..onEarned();
      expect(await l.outcome, RewardedAdOutcome.earned);
      l.onDismissed();
      l.onFailedToShow();
      await tick();
      expect(await l.outcome, RewardedAdOutcome.earned);
    },
  );
  test('earned then dismissed: earned', () async {
    final l = make()
      ..onEarned()
      ..onDismissed();
    expect(await l.outcome, RewardedAdOutcome.earned);
  });
  test('dismissed with no earned: dismissed after the grace', () async {
    final l = make()..onDismissed();
    expect(await l.outcome, RewardedAdOutcome.dismissed);
  });
  test(
    'reversed order (dismissed, then earned within grace): earned, not lost',
    () async {
      final l = make()..onDismissed();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      l.onEarned();
      expect(await l.outcome, RewardedAdOutcome.earned);
    },
  );
  test('failed to show with no earned: failed', () async {
    final l = make()..onFailedToShow();
    expect(await l.outcome, RewardedAdOutcome.failed);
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
