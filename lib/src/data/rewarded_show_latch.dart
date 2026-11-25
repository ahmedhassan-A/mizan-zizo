import 'dart:async';

import 'rewarded_ad.dart';

/// يحوّل أحداث SDK الإعلان المكافأ إلى نتيجة واحدة. منطق صرف (بلا SDK) فيُختبر مباشرة.
/// العقد المعتمد على ما هو موثّق رسميًّا: onUserEarnedReward وonAdDismissedFullScreenContent
/// وonAdFailedToShowFullScreenContent أحداث منفصلة، ولا توثيق رسمي لترتيبها. فنحن:
/// - نكمل بـ earned فور حدث الاكتساب ولو الإعلان لسه على الشاشة (مرة واحدة).
/// - عند الإغلاق ننتظر مهلة قصيرة محدودة لحدث اكتساب قد يصل بترتيب معكوس قبل أن نبلغ
///   dismissed، حتى لا نخسر مكافأة مستحقة بسبب الترتيب.
/// - الفشل في العرض يكمل failed إن لم يحدث اكتساب قبله.
class RewardedShowLatch {
  RewardedShowLatch({this.dismissGrace = const Duration(seconds: 2)});
  final Duration dismissGrace;
  final _done = Completer<RewardedAdOutcome>();
  bool _earned = false;

  Future<RewardedAdOutcome> get outcome => _done.future;

  void onEarned() {
    _earned = true;
    if (!_done.isCompleted) _done.complete(RewardedAdOutcome.earned);
  }

  void onDismissed() {
    if (_done.isCompleted) return;
    Timer(dismissGrace, () {
      if (!_done.isCompleted) {
        _done.complete(
          _earned ? RewardedAdOutcome.earned : RewardedAdOutcome.dismissed,
        );
      }
    });
  }

  void onFailedToShow() {
    if (!_done.isCompleted) {
      _done.complete(
        _earned ? RewardedAdOutcome.earned : RewardedAdOutcome.failed,
      );
    }
  }
}
