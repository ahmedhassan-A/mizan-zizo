import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'rewarded_ad.dart';

/// حالة موافقة الإعلانات كما أبلغتها المنصة. الافتراضي مغلق: لا طلب إعلان ولا زر خيارات.
class AdConsentState {
  const AdConsentState({this.canRequestAds = false, this.privacyOptionsRequired = false});
  final bool canRequestAds;
  final bool privacyOptionsRequired;
}

/// حدّ منصة الموافقة (UMP). [refresh] = دورة Google الرسمية كاملة (تحديث المعلومات،
/// ثم النموذج لو لزم، ثم canRequestAds + حالة زر خيارات الخصوصية).
abstract class AdConsentPlatform {
  Future<AdConsentState> refresh();
  Future<void> showPrivacyOptions();

  /// قراءة جديدة لـcanRequestAds (لا تُخزَّن): اختيار المستخدم قد يتغير بين الطلبات.
  Future<bool> canRequestNow();
}

/// null = لا إعلانات في هذا البناء (لا معرّف وحدة): لا يلمس التطبيق UMP أصلًا.
final adConsentPlatformProvider = Provider<AdConsentPlatform?>((_) => null);

class AdConsentController extends Notifier<AdConsentState> {
  Future<void>? _launch;
  Future<void>? _inflight;

  @override
  AdConsentState build() => const AdConsentState();

  Future<bool> _run(AdConsentPlatform p) async {
    try {
      state = await p.refresh();
      return true;
    } catch (_) {
      state = const AdConsentState();
      return false;
    }
  }

  /// تحديث الموافقة عند إقلاع التطبيق (الدليل الرسمي: في كل إقلاع). يُنفَّذ مرة، ويُعاد
  /// المحاولة في الطلب التالي لو فشل.
  Future<void> start() {
    final p = ref.read(adConsentPlatformProvider);
    if (p == null) return Future.value();
    return _launch ??= _run(p).then((ok) {
      if (!ok) _launch = null;
    });
  }

  /// تحديث بعد تغيير المستخدم لخياراته؛ طلبات متزامنة تشارك نفس التنفيذ.
  Future<void> refresh() {
    final p = ref.read(adConsentPlatformProvider);
    if (p == null) return Future.value();
    return _inflight ??= _run(p).then((_) {}).whenComplete(() => _inflight = null);
  }

  Future<void> showPrivacyOptions() async {
    final p = ref.read(adConsentPlatformProvider);
    if (p == null || !state.privacyOptionsRequired) return;
    try {
      await p.showPrivacyOptions();
    } catch (_) {}
    await refresh();
  }

  /// يضمن تحديث الإقلاع (وقد يعرض نموذجًا بشريًّا، بلا مهلة)، ثم قراءة canRequestAds
  /// طازجة من المنصة في كل استدعاء. لا يُخزَّن منطقي الإذن.
  Future<bool> canRequestAds() async {
    await start();
    return canRequestNow();
  }

  Future<bool> canRequestNow() async {
    final p = ref.read(adConsentPlatformProvider);
    if (p == null) return false;
    bool fresh;
    try {
      fresh = await p.canRequestNow();
    } catch (_) {
      fresh = false;
    }
    state = AdConsentState(canRequestAds: fresh, privacyOptionsRequired: state.privacyOptionsRequired);
    return fresh;
  }
}

final adConsentProvider = NotifierProvider<AdConsentController, AdConsentState>(AdConsentController.new);

/// بوابة الموافقة قبل أي طلب إعلان. false = لا يُطلب إعلان (فشل مغلق).
abstract class AdConsentGate {
  /// قد تنتظر تحديث الموافقة ونموذجًا بشريًّا؛ تُستدعى خارج أي مهلة تحميل.
  Future<bool> canRequestAds();

  /// قراءة طازجة سريعة بلا نموذج ولا تحديث (للفحص داخل مرحلة التحميل).
  Future<bool> canRequestNow();
}

class FnAdConsentGate implements AdConsentGate {
  FnAdConsentGate(this._ensure, this._now);
  final Future<bool> Function() _ensure;
  final Future<bool> Function() _now;
  @override
  Future<bool> canRequestAds() => _ensure();
  @override
  Future<bool> canRequestNow() => _now();
}

/// يغلّف بوابة الإعلانات: لا يمسّ الموافقة ولا الـSDK إلا لو [configured] (معرّف وحدة
/// موجود)، ولا يحمّل إعلانًا إلا لو سمحت [gate]. بلا موافقة النتيجة «غير متاح».
class ConsentGatedRewardedGateway implements RewardedAdGateway, ConsentAwareGateway {
  ConsentGatedRewardedGateway({required this.inner, required this.gate, required this.configured});
  final RewardedAdGateway inner;
  final AdConsentGate gate;
  final bool Function() configured;

  /// مرحلة الموافقة (قد تنتظر نموذجًا يقرؤه المستخدم): يستدعيها الطالب قبل مهلة التحميل
  /// ولا تدخل فيها. false = لا إعلان (غير مُهيّأ، أو لا موافقة، أو خطأ).
  @override
  Future<bool> ensureConsent() async {
    if (!configured()) return false;
    try {
      return await gate.canRequestAds();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<PreparedRewardedAd?> prepare() async {
    // فحص طازج سريع هنا (بلا نموذج): لا تحميل بلا إذن حتى لو استُدعيت مباشرة. فحص الإذن
    // الكامل (مع النموذج) تم قبل مهلة التحميل في ensureConsent.
    if (!configured()) return null;
    bool ok;
    try {
      ok = await gate.canRequestNow();
    } catch (_) {
      ok = false;
    }
    if (!ok) return null;
    return inner.prepare();
  }
}

/// حدّ رقيق فوق UMP SDK حتى يُختبر المنطق بلا SDK حقيقي. أخطاء النماذج تصل كنص أو null.
abstract class UmpApi {
  void requestConsentInfoUpdate(void Function() onSuccess, void Function(String error) onFailure);
  void loadAndShowConsentFormIfRequired(void Function(String? error) done);
  Future<bool> canRequestAds();
  Future<bool> privacyOptionsRequired();
  void showPrivacyOptionsForm(void Function(String? error) done);
}

class RealUmpApi implements UmpApi {
  @override
  void requestConsentInfoUpdate(void Function() onSuccess, void Function(String error) onFailure) =>
      ConsentInformation.instance.requestConsentInfoUpdate(
        ConsentRequestParameters(),
        onSuccess,
        (e) => onFailure('${e.errorCode}'),
      );

  @override
  void loadAndShowConsentFormIfRequired(void Function(String? error) done) =>
      ConsentForm.loadAndShowConsentFormIfRequired((e) => done(e == null ? null : '${e.errorCode}'));

  @override
  Future<bool> canRequestAds() => ConsentInformation.instance.canRequestAds();

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  void showPrivacyOptionsForm(void Function(String? error) done) =>
      ConsentForm.showPrivacyOptionsForm((e) => done(e == null ? null : '${e.errorCode}'));
}

/// الدورة الرسمية (developers.google.com/admob/flutter/privacy): تحديث المعلومات، ثم
/// النموذج لو لزم (فقط بعد نجاح التحديث)، ثم canRequestAds وحالة خيارات الخصوصية. فشل
/// التحديث أو النموذج لا يُسقط التحقق: الدليل يقول اسأل canRequestAds (موافقة سابقة).
/// منطق الدورة مختبر عبر [UmpApi] مزيّف؛ الـSDK الحقيقي وجهاز ورسالة AdMob غير مختبرين.
class UmpAdConsentPlatform implements AdConsentPlatform {
  UmpAdConsentPlatform([UmpApi? api]) : _api = api ?? RealUmpApi();
  final UmpApi _api;

  Future<bool> _update() {
    final c = Completer<bool>();
    _api.requestConsentInfoUpdate(() {
      try {
        _api.loadAndShowConsentFormIfRequired((_) => c.complete(true));
      } catch (_) {
        c.complete(false);
      }
    }, (_) => c.complete(false));
    return c.future;
  }

  @override
  Future<AdConsentState> refresh() async {
    await _update();
    final can = await _api.canRequestAds();
    var required = false;
    try {
      required = await _api.privacyOptionsRequired();
    } catch (_) {}
    return AdConsentState(canRequestAds: can, privacyOptionsRequired: required);
  }

  @override
  Future<bool> canRequestNow() => _api.canRequestAds();

  @override
  Future<void> showPrivacyOptions() {
    final c = Completer<void>();
    _api.showPrivacyOptionsForm((_) => c.complete());
    return c.future;
  }
}
