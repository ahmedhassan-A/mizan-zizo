import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';
import 'ad_consent.dart';
import 'pricing_service.dart';

/// نتيجة محاولة عرض إعلان المكافأة.
/// المكافأة لا تُمنح إلا في [earned] (ردّ «اكتسب المستخدم المكافأة» من المنصة نفسها).
/// [accountChanged] ينتجه الطالب نفسه، لا المصدر: الحساب تغيّر أثناء الإعلان: المكافأة الحقيقية تُحفظ لحسابها الأصلي ولا تُمنح للحساب الجديد.
enum RewardedAdOutcome {
  earned,
  dismissed,
  unavailable,
  failed,
  accountChanged,

  /// الموافقة على الإعلانات غير ممنوحة: لا تحميل ولا فتح.
  consentRequired,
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
  /// [onEarned] يُستدعى مرة عند حدث «اكتسب» الحقيقي من المنصة، مستقلًّا عن اكتمال
  /// الـFuture: لو وصل بعد الإغلاق أو بعد سقف الأمان يُحتسب أيضًا (لنطاق الطلب الأصلي).
  Future<RewardedAdOutcome> show({required void Function() onEarned});

  /// يحرر الإعلان لو لم يُعرض (مثلًا وصل متأخرًا بعد انتهاء مهلة التحميل).
  void dispose();
}

/// حدّ الاتصال بمنصة الإعلانات. لا SDK مربوط بعد: التنفيذ الافتراضي
/// [UnavailableRewardedAdGateway] يقول «غير متاح» بصدق.
/// [prepare] تحمّل إعلانًا ولا تعرض شيئًا؛ null = لا إعلان متاح (غير مُهيّأ).
abstract class RewardedAdGateway {
  Future<PreparedRewardedAd?> prepare();
}

/// بوابة تحتاج مرحلة موافقة بشرية قبل التحميل (نموذج UMP قد يبقى مفتوحًا أي مدة). الطالب
/// ينتظرها بلا مهلة تحميل، ثم يبدأ مهلة التحميل بعدها فقط. false = لا إعلان.
abstract class ConsentAwareGateway {
  Future<AdPermission> ensureConsent();
}

/// سقف انتظار مرحلة الموافقة كلها (قراءة النموذج مسموحة طويلًا): لو لم يصل ردّ نهائيًّا
/// يتحرر الزر بنتيجة failed بدل أن يبقى مشغولًا للأبد. ليس مهلة تحميل إعلان.
final rewardedConsentWaitCapProvider = Provider<Duration>((_) => const Duration(minutes: 12));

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
/// اكتساب حقيقي يصل بعده يُمنح لنطاقه الأصلي (لا خسارة صامتة) دون تحرير الزر مرة ثانية.
final rewardedAdShowCapProvider = Provider<Duration>(
  (ref) => const Duration(minutes: 15),
);

/// يطلب مكافأة «قارن» 12 ساعة: اختياري، وبعد ردّ اكتساب حقيقي فقط.
/// - لا يعرض إعلانًا لو الأداة مفتوحة أصلًا (لا تمديد ولا إعلان بلا مقابل).
/// - طلب واحد في الوقت نفسه (نقرة مزدوجة لا تعرض إعلانين ولا تمنح مرتين).
/// - مرحلتان: تحميل بمهلته، ثم عرض بلا مهلة قصيرة (سقف أمان فقط). إعلان يصل متأخرًا
///   بعد مهلة التحميل يُحرَّر ولا يُعرض.
/// - أي استثناء من المصدر = failed بلا منح.
/// - يُسجَّل نطاق الحساب قبل الإعلان؛ لو تغيّر عند الردّ: accountChanged، والمنح يُحفظ للنطاق الأصلي لا الحالي.
/// - المنح محلي ومحفوظ بنطاقه (انظر CompareUnlockEndsAt): ليس استحقاقًا خادميًّا.
class RewardedCompareRequester {
  RewardedCompareRequester(this._ref);
  final Ref _ref;
  bool _busy = false;

  /// منح واحد لكل نطاق لكل طلب (idempotent): كل طلب ينتج حدث اكتساب واحدًا على الأكثر.
  void _credit(String scope) {
    final existing = _ref
        .read(compareUnlockEndsAtProvider.notifier)
        .endsFor(scope);
    // اكتساب متأخر وفيه منح حيّ لنفس النطاق: لا تمديد مزدوج.
    if (existing != null && existing.isAfter(mizanNow())) return;
    _ref
        .read(compareUnlockEndsAtProvider.notifier)
        .grantUntilForScope(scope, mizanNow().add(kCompareUnlockWindow));
    _ref.read(freshnessClockProvider.notifier).touch();
  }

  /// نتيجة العرض بعد اكتساب حقيقي: earned للحساب نفسه، accountChanged لو تغيّر
  /// (المنح محفوظ للنطاق الأصلي في الحالتين).
  RewardedAdOutcome _earnedResult(String scope) =>
      _ref.read(compareUnlockEndsAtProvider.notifier).scope == scope
      ? RewardedAdOutcome.earned
      : RewardedAdOutcome.accountChanged;

  Future<RewardedAdOutcome?> request() async {
    if (_busy) return null;
    _busy = true;
    try {
      await _ref.read(compareUnlockEndsAtProvider.notifier).ensureLoaded();
      if (_ref.read(compareUnlockProvider)) return null;
      final scope = _ref.read(compareUnlockEndsAtProvider.notifier).scope;
      final RewardedAdOutcome outcome;
      var credited = false;
      // منح واحد لكل طلب مهما تكرر حدث الاكتساب أو الـFuture.
      void creditOnce() {
        if (credited) return;
        credited = true;
        _credit(scope);
      }

      try {
        final gateway = _ref.read(rewardedAdGatewayProvider);
        if (gateway is ConsentAwareGateway) {
          final AdPermission perm;
          try {
            perm = await (gateway as ConsentAwareGateway).ensureConsent().timeout(_ref.read(rewardedConsentWaitCapProvider));
          } on TimeoutException {
            // لا ردّ من مرحلة الموافقة: نحرر الزر. أي ردّ متأخر لا يبدأ تحميلًا ولا يمنح شيئًا.
            return RewardedAdOutcome.failed;
          }
          if (perm == AdPermission.notConfigured) return RewardedAdOutcome.unavailable;
          if (perm == AdPermission.technicalFailure) return RewardedAdOutcome.failed;
          if (perm == AdPermission.consentMissing) return RewardedAdOutcome.consentRequired;
        }
        final loading = gateway.prepare();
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
        final shown = ad.show(onEarned: creditOnce);
        try {
          outcome = await shown.timeout(_ref.read(rewardedAdShowCapProvider));
        } on TimeoutException {
          // لا ردّ من المصدر: نحرر الزر. حدث «اكتسب» الحقيقي بعدها يمرّ عبر onEarned
          // (أو عبر اكتمال الـFuture بـ earned) ويُمنح لنطاقه الأصلي مرة واحدة.
          shown
              .then((late) {
                if (late == RewardedAdOutcome.earned) creditOnce();
              })
              .catchError((_) {});
          rethrow;
        }
      } catch (_) {
        return credited ? _earnedResult(scope) : RewardedAdOutcome.failed;
      }
      if (outcome == RewardedAdOutcome.earned) creditOnce();
      if (credited) return _earnedResult(scope);
      return outcome;
    } finally {
      _busy = false;
    }
  }
}

final rewardedCompareRequesterProvider = Provider<RewardedCompareRequester>(
  (ref) => RewardedCompareRequester(ref),
);
