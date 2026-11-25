import 'dart:async';

import 'rewarded_ad.dart';

/// يحوّل أحداث SDK الإعلان المكافأ إلى (أ) نتيجة واجهة واحدة و(ب) استدعاء [onEarned] مستقل.
/// العقد الموثّق رسميًّا (developers.google.com/admob/android/rewarded و/ios/rewarded):
/// لإعلانات Google يأتي حدث الاكتساب قبل حدث الإغلاق. في الوساطة تحدده الشبكة الثالثة
/// (والمحوّلات ذات callback الإغلاق الوحيد تستدعي الاكتساب أولًا). لا نعتمد على مهلة:
/// - [onEarned] يُستدعى مرة واحدة فور حدث الاكتساب مهما كان توقيته بالنسبة للإغلاق.
/// - لا يُحرَّر الإعلان عند الإغلاق بلا اكتساب إلا بعد [deferredDispose]؛ لأن إضافة
///   Flutter تُسقط الأحداث الواردة بعد disposeAd. هذا تنظيف موارد لا مهلة مكافأة،
///   وأي اكتساب بعده غير مضمون أصلًا بحسب التوثيق (الاكتساب قبل الإغلاق).
/// - فشل العرض: لا مكافأة ممكنة، فيُحرَّر فورًا.
class RewardedShowLatch {
  RewardedShowLatch({
    required this.onEarned,
    required this.disposeAd,
    this.deferredDispose = const Duration(minutes: 15),
  });
  final void Function() onEarned;
  final void Function() disposeAd;
  final Duration deferredDispose;
  final _done = Completer<RewardedAdOutcome>();
  Timer? _timer;
  bool _earned = false;
  bool _dismissed = false;
  bool _disposed = false;

  Future<RewardedAdOutcome> get outcome => _done.future;

  void _dispose() {
    _timer?.cancel();
    if (_disposed) return;
    _disposed = true;
    disposeAd();
  }

  void onUserEarned() {
    if (_earned) return;
    _earned = true;
    onEarned();
    if (!_done.isCompleted) _done.complete(RewardedAdOutcome.earned);
    if (_dismissed) _dispose();
  }

  void onDismissed() {
    _dismissed = true;
    if (!_done.isCompleted) _done.complete(RewardedAdOutcome.dismissed);
    if (_earned) {
      _dispose();
    } else {
      _timer = Timer(deferredDispose, _dispose);
    }
  }

  void onFailedToShow() {
    if (!_done.isCompleted) {
      _done.complete(
        _earned ? RewardedAdOutcome.earned : RewardedAdOutcome.failed,
      );
    }
    _dispose();
  }
}
