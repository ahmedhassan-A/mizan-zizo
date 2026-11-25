import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'rewarded_ad.dart';

/// بوابة الموافقة قبل أي طلب إعلان. false = لا يُطلب إعلان (فشل مغلق).
abstract class AdConsentGate {
  Future<bool> canRequestAds();
}

/// يغلّف بوابة الإعلانات: لا يمسّ الموافقة ولا الـSDK إلا لو [configured] (معرّف وحدة
/// موجود)، ولا يحمّل إعلانًا إلا لو سمحت [gate]. بلا موافقة النتيجة «غير متاح» كما هي
/// اليوم، فلا مكافأة ولا فتح للمقارنة.
class ConsentGatedRewardedGateway implements RewardedAdGateway {
  ConsentGatedRewardedGateway({required this.inner, required this.gate, required this.configured});
  final RewardedAdGateway inner;
  final AdConsentGate gate;
  final bool Function() configured;

  @override
  Future<PreparedRewardedAd?> prepare() async {
    if (!configured()) return null;
    bool ok;
    try {
      ok = await gate.canRequestAds();
    } catch (_) {
      ok = false;
    }
    if (!ok) return null;
    return inner.prepare();
  }
}

/// دورة UMP الرسمية (developers.google.com/admob/flutter/privacy): تحديث معلومات
/// الموافقة، ثم عرض النموذج لو لزم، ثم canRequestAds. أي خطأ يعني false. التحديث ينفَّذ
/// مرة لكل جلسة (يُعاد عند الفشل). غير مختبر على SDK/جهاز حقيقي ولا على رسالة AdMob فعلية.
class UmpAdConsentGate implements AdConsentGate {
  Future<void>? _session;

  Future<void> _update() {
    final c = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        try {
          final done = Completer<void>();
          ConsentForm.loadAndShowConsentFormIfRequired((_) => done.complete());
          await done.future;
          c.complete();
        } catch (e) {
          c.completeError(e);
        }
      },
      (error) => c.completeError(StateError('consent update failed ${error.errorCode}')),
    );
    return c.future;
  }

  @override
  Future<bool> canRequestAds() async {
    try {
      await (_session ??= _update());
    } catch (_) {
      _session = null;
      // فشل التحديث: قد تكون هناك موافقة محفوظة من جلسة سابقة (الدليل الرسمي)، فنسأل SDK.
    }
    return ConsentInformation.instance.canRequestAds();
  }
}
