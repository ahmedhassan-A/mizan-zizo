import 'dart:async';

import 'package:mizan/src/data/rewarded_ad.dart';

/// Gateway for tests. [showRun] is what the on-screen phase does; [loadRun]
/// is the load phase (null = ready at once).
class FakeRewardedGateway implements RewardedAdGateway {
  FakeRewardedGateway(this.showRun, {this.loadRun});
  Future<RewardedAdOutcome> Function() showRun;
  Future<void> Function()? loadRun;
  int prepares = 0;
  int shows = 0;
  int disposed = 0;

  @override
  Future<PreparedRewardedAd?> prepare() async {
    prepares++;
    await loadRun?.call();
    return _Ad(this);
  }
}

class _Ad implements PreparedRewardedAd {
  _Ad(this.g);
  final FakeRewardedGateway g;
  @override
  Future<RewardedAdOutcome> show() {
    g.shows++;
    return g.showRun();
  }

  @override
  void dispose() => g.disposed++;
}

FakeRewardedGateway outcomeGateway(RewardedAdOutcome o) =>
    FakeRewardedGateway(() async => o);
