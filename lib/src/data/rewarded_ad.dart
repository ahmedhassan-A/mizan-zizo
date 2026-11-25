import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';
import 'pricing_service.dart';

/// نتيجة محاولة عرض إعلان المكافأة، كما يبلّغها مصدر الإعلان.
/// المكافأة لا تُمنح إلا في [earned] (ردّ «اكتسب المستخدم المكافأة» من المنصة نفسها).
/// [accountChanged] ينتجه الطالب نفسه، لا المصدر: الحساب تغيّر أثناء الإعلان فلا منح.
enum RewardedAdOutcome {
  earned,
  dismissed,
  unavailable,
  failed,
  accountChanged,
}

/// حدّ الاتصال بمنصة الإعلانات. لا يوجد SDK مربوط بعد: التنفيذ الافتراضي
/// [UnavailableRewardedAdGateway] يقول «غير متاح» بصدق. ربط AdMob الحقيقي يأتي
/// لاحقًا كتنفيذ لهذا الحد فقط، بعد فحص سياسة وأهلية المنصة والاعتماديات.
abstract class RewardedAdGateway {
  Future<RewardedAdOutcome> showRewarded();
}

class UnavailableRewardedAdGateway implements RewardedAdGateway {
  const UnavailableRewardedAdGateway();
  @override
  Future<RewardedAdOutcome> showRewarded() async =>
      RewardedAdOutcome.unavailable;
}

final rewardedAdGatewayProvider = Provider<RewardedAdGateway>(
  (ref) => const UnavailableRewardedAdGateway(),
);

/// أقصى مدة ننتظرها ردّ المصدر قبل اعتبار المحاولة فاشلة. ردّ متأخر بعدها يُهمَل
/// ولا يمنح شيئًا. (مصدر حقيقي لازم يغلق إعلانه هو الآخر عند انتهاء المهلة.)
final rewardedAdTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);

/// يطلب مكافأة «قارن» 12 ساعة: اختياري، وبعد ردّ اكتساب حقيقي فقط.
/// - لا يعرض إعلانًا لو الأداة مفتوحة أصلًا (لا تمديد ولا إعلان بلا مقابل).
/// - طلب واحد في الوقت نفسه (نقرة مزدوجة لا تعرض إعلانين ولا تمنح مرتين).
/// - أي استثناء من المصدر أو انتهاء المهلة = failed بلا منح؛ والردّ المتأخر مُهمَل.
/// - يُسجَّل نطاق الحساب قبل الإعلان؛ لو تغيّر عند الردّ (دخول/خروج/تبديل) لا يُمنح
///   أحد: النتيجة accountChanged.
/// - المنح محلي ومحفوظ بنطاقه (انظر CompareUnlockEndsAt): ليس استحقاقًا خادميًّا.
class RewardedCompareRequester {
  RewardedCompareRequester(this._ref);
  final Ref _ref;
  bool _busy = false;

  Future<RewardedAdOutcome?> request() async {
    if (_busy) return null;
    if (_ref.read(compareUnlockProvider)) return null;
    _busy = true;
    try {
      final scope = _ref.read(compareUnlockEndsAtProvider.notifier).scope;
      RewardedAdOutcome outcome;
      try {
        outcome = await _ref
            .read(rewardedAdGatewayProvider)
            .showRewarded()
            .timeout(_ref.read(rewardedAdTimeoutProvider));
      } catch (_) {
        outcome = RewardedAdOutcome.failed;
      }
      if (outcome == RewardedAdOutcome.earned) {
        final notifier = _ref.read(compareUnlockEndsAtProvider.notifier);
        if (notifier.scope != scope) return RewardedAdOutcome.accountChanged;
        notifier.grantUntil(mizanNow().add(kCompareUnlockWindow));
        _ref.read(freshnessClockProvider.notifier).touch();
      }
      return outcome;
    } finally {
      _busy = false;
    }
  }
}

final rewardedCompareRequesterProvider = Provider<RewardedCompareRequester>(
  (ref) => RewardedCompareRequester(ref),
);
