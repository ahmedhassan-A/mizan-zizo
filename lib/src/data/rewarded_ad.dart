import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';
import 'pricing_service.dart';

/// نتيجة محاولة عرض إعلان المكافأة.
/// المكافأة لا تُمنح إلا في [earned] (ردّ «اكتسب المستخدم المكافأة» من المنصة نفسها).
/// [accountChanged] ينتجه الطالب نفسه، لا المصدر: الحساب تغيّر أثناء الإعلان فلا منح.
enum RewardedAdOutcome {
  earned,
  dismissed,
  unavailable,
  failed,
  accountChanged,
}

/// إعلان جاهز للعرض (تحميل انتهى). [show] تكتمل بنتيجة واحدة:
/// - earned: منصة الإعلانات أبلغت اكتساب المكافأة (يجوز إكمالها لحظة الاكتساب
///   والإعلان لسه على الشاشة).
/// - dismissed: أُغلق الإعلان قبل الاكتساب.
/// - failed: فشل العرض نفسه.
/// على التنفيذ أن يكمل [show] دائمًا عند أي نهاية (اكتساب / إغلاق / فشل عرض) وأن يحرر
/// موارد الإعلان. المدة على الشاشة غير محدودة هنا عمدًا: المستخدم قد يشاهد إعلانًا
/// طويلًا مشروعًا، ولا نريد ضياع مكافأة مستحقة بمؤقت عام.
abstract class PreparedRewardedAd {
  Future<RewardedAdOutcome> show();

  /// يحرر الإعلان لو لم يُعرض (مثلًا وصل متأخرًا بعد انتهاء مهلة التحميل).
  void dispose();
}

/// حدّ الاتصال بمنصة الإعلانات. لا SDK مربوط بعد: التنفيذ الافتراضي
/// [UnavailableRewardedAdGateway] يقول «غير متاح» بصدق.
/// [prepare] تحمّل إعلانًا ولا تعرض شيئًا؛ null = لا إعلان متاح (غير مُهيّأ).
abstract class RewardedAdGateway {
  Future<PreparedRewardedAd?> prepare();
}

class UnavailableRewardedAdGateway implements RewardedAdGateway {
  const UnavailableRewardedAdGateway();
  @override
  Future<PreparedRewardedAd?> prepare() async => null;
}

final rewardedAdGatewayProvider = Provider<RewardedAdGateway>(
  (ref) => const UnavailableRewardedAdGateway(),
);

/// مهلة مرحلة التحميل فقط (لا تشمل زمن الإعلان على الشاشة). المصدر الحقيقي لازم
/// يعمل خطأ تحميل خاص به قبلها عادةً؛ هذه شبكة أمان للتعليق.
final rewardedAdLoadTimeoutProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 30),
);

/// سقف أمان لمرحلة العرض: لو لم يصل أي ردّ (اكتساب/إغلاق/فشل) خلال هذه المدة يُعتبر
/// فاشلًا ويتحرر الزر. ليس مؤقتًا لحدّ الإعلان، فأطول إعلان مكافأة مشروع أقصر منه بكثير؛
/// اكتساب يصل بعد هذا السقف لا يُمنح. موثّق كحدّ، لا كسياسة منتج.
final rewardedAdShowCapProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 15),
);

/// يطلب مكافأة «قارن» 12 ساعة: اختياري، وبعد ردّ اكتساب حقيقي فقط.
/// - لا يعرض إعلانًا لو الأداة مفتوحة أصلًا (لا تمديد ولا إعلان بلا مقابل).
/// - طلب واحد في الوقت نفسه (نقرة مزدوجة لا تعرض إعلانين ولا تمنح مرتين).
/// - مرحلتان: تحميل بمهلته، ثم عرض بلا مهلة قصيرة (سقف أمان فقط). إعلان يصل متأخرًا
///   بعد مهلة التحميل يُحرَّر ولا يُعرض.
/// - أي استثناء من المصدر = failed بلا منح.
/// - يُسجَّل نطاق الحساب قبل الإعلان؛ لو تغيّر عند الردّ لا يُمنح أحد: accountChanged.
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
      final RewardedAdOutcome outcome;
      try {
        final loading = _ref.read(rewardedAdGatewayProvider).prepare();
        PreparedRewardedAd? ad;
        try {
          ad = await loading.timeout(_ref.read(rewardedAdLoadTimeoutProvider));
        } on Exception {
          // انتهت المهلة أو فشل التحميل: لو وصل الإعلان بعدها نحرره.
          loading.then((late) => late?.dispose()).catchError((_) {});
          rethrow;
        }
        if (ad == null) {
          return RewardedAdOutcome.unavailable;
        }
        outcome = await ad.show().timeout(_ref.read(rewardedAdShowCapProvider));
      } catch (_) {
        return RewardedAdOutcome.failed;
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
