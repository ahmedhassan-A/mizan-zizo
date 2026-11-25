import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'rewarded_ad.dart';

/// حالة موافقة الإعلانات كما أبلغتها المنصة. الافتراضي مغلق: لا طلب إعلان ولا زر خيارات.
class AdConsentState {
  const AdConsentState({this.canRequestAds = false, this.privacyOptionsRequired = false, this.privacyStatusKnown = true});
  final bool canRequestAds;
  final bool privacyOptionsRequired;

  /// false = قراءة حالة زر الخصوصية فشلت: يحتفظ المتحكم بالقيمة السابقة بدل إخفاء زر لازم.
  final bool privacyStatusKnown;
}

/// نتيجة مرحلة الموافقة قبل الطلب (تفرّق الأسباب كي تكون رسالة المستخدم صادقة).
enum AdPermission { allowed, notConfigured, consentMissing, technicalFailure }

/// حدّ منصة الموافقة (UMP). [refresh] = دورة Google الرسمية كاملة (تحديث المعلومات،
/// ثم النموذج لو لزم، ثم canRequestAds + حالة زر خيارات الخصوصية).
abstract class AdConsentPlatform {
  Future<AdConsentState> refresh();

  /// بعد نموذج الخيارات: إعادة قراءة canRequestAds وحالة الزر فقط (لا دورة تحديث ونموذج كاملة).
  Future<AdConsentState> reread();
  Future<void> showPrivacyOptions();

  /// قراءة جديدة لـcanRequestAds (لا تُخزَّن): اختيار المستخدم قد يتغير بين الطلبات.
  Future<bool> canRequestNow();
}

/// null = لا إعلانات في هذا البناء (لا معرّف وحدة): لا يلمس التطبيق UMP أصلًا.
final adConsentPlatformProvider = Provider<AdConsentPlatform?>((_) => null);

/// سقف أمان لعملية UMP واحدة لم يرجع ردّها (ردّ native مفقود): بعده تُفرَج السلسلة.
/// طويل عمدًا (قراءة المستخدم للنموذج ليست فشلًا). الردّ المتأخر بعد السقف يُهمَل.
final adConsentOpCapProvider = Provider<Duration>((_) => const Duration(minutes: 10));

class AdConsentController extends Notifier<AdConsentState> {
  Future<void>? _launch;
  Future<void>? _inflight;
  Future<void> _tail = Future.value();
  bool _nativeLive = false;

  @override
  AdConsentState build() => const AdConsentState();

  /// عمليات UMP تُنفَّذ واحدة بعد الأخرى. السقف يحرّر الواجهة فقط (المتصل يحصل على
  /// ok=false)؛ لكنه لا يلغي العملية native: ما دامت لم ترجع لا تبدأ عملية جديدة فوقها
  /// (تفشل مغلقة فورًا)، وردّها المتأخر يُهمَل ولا يكتب حالة. تُفرَج السلامة فقط عند
  /// رجوعها فعلًا.
  Future<({bool ok, Object? value})> _serial(Future<Object?> Function() op) {
    final cap = ref.read(adConsentOpCapProvider);
    final c = Completer<({bool ok, Object? value})>();
    var started = false;
    // انتظار الدور محدود أيضًا: من تخلّى عنه الطالب لا يُنفَّذ لاحقًا بلا منتظر.
    final waitTimer = Timer(cap, () {
      if (!started && !c.isCompleted) c.complete((ok: false, value: null));
    });
    _tail = _tail.then((_) async {
      started = true;
      waitTimer.cancel();
      if (c.isCompleted) return;
      if (_nativeLive) {
        c.complete((ok: false, value: null));
        return;
      }
      final raw = Future<Object?>.sync(op);
      _nativeLive = true;
      // يُفرَج عند رجوع native فعلًا (نجاحًا أو خطأ)، لا عند السقف.
      unawaited(raw.then<void>((_) {}, onError: (_) {}).whenComplete(() => _nativeLive = false));
      try {
        c.complete((ok: true, value: await raw.timeout(cap)));
      } catch (_) {
        c.complete((ok: false, value: null));
      }
    });
    return c.future;
  }

  AdConsentState _merge(AdConsentState next) => AdConsentState(
        canRequestAds: next.canRequestAds,
        privacyOptionsRequired: next.privacyStatusKnown ? next.privacyOptionsRequired : state.privacyOptionsRequired,
      );

  Future<bool> _run(AdConsentPlatform p, Future<AdConsentState> Function() read) async {
    final r = await _serial(read);
    final ok = r.ok ? r.value as AdConsentState : null;
    if (ok == null) {
      // فشل أو سقف: مغلق للإذن، لكن زر الخصوصية اللازم لا يختفي بسبب عطل عابر.
      state = AdConsentState(canRequestAds: false, privacyOptionsRequired: state.privacyOptionsRequired);
      return false;
    }
    state = _merge(ok);
    return true;
  }

  /// تحديث الموافقة عند إقلاع التطبيق (الدليل الرسمي: في كل إقلاع). يُنفَّذ مرة، ويُعاد
  /// في الطلب التالي لو فشل أو انتهى سقفه.
  Future<void> start() {
    final p = ref.read(adConsentPlatformProvider);
    if (p == null) return Future.value();
    return _launch ??= _run(p, p.refresh).then((ok) {
      if (!ok) _launch = null;
    });
  }

  /// دورة كاملة (تحديث ثم نموذج لو لزم)؛ طلبات متزامنة تشارك نفس التنفيذ.
  Future<void> refresh() {
    final p = ref.read(adConsentPlatformProvider);
    if (p == null) return Future.value();
    return _inflight ??= _run(p, p.refresh).then((_) {}).whenComplete(() => _inflight = null);
  }

  /// يعرض نموذج الخيارات ثم يعيد قراءة الإذن وحالة الزر فقط (بلا تحديث ولا نموذج جديد).
  Future<void> showPrivacyOptions() async {
    final p = ref.read(adConsentPlatformProvider);
    if (p == null || !state.privacyOptionsRequired) return;
    await _serial(p.showPrivacyOptions);
    await _run(p, p.reread);
  }

  /// يضمن تحديث الإقلاع (وقد يعرض نموذجًا بشريًّا)، ثم قراءة canRequestAds طازجة من
  /// المنصة في كل استدعاء. لا يُخزَّن منطقي الإذن.
  Future<bool> canRequestAds() async {
    await start();
    // فشل التحديث تقنيًّا (خطأ، سقف، أو عملية native سابقة ما زالت حيّة): ليس «لا موافقة».
    if (_launch == null && ref.read(adConsentPlatformProvider) != null) {
      throw StateError('consent update unavailable');
    }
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
  Future<AdPermission> ensureConsent() async {
    if (!configured()) return AdPermission.notConfigured;
    try {
      return await gate.canRequestAds() ? AdPermission.allowed : AdPermission.consentMissing;
    } catch (_) {
      return AdPermission.technicalFailure;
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
    return reread();
  }

  @override
  Future<AdConsentState> reread() async {
    final can = await _api.canRequestAds();
    try {
      return AdConsentState(canRequestAds: can, privacyOptionsRequired: await _api.privacyOptionsRequired());
    } catch (_) {
      return AdConsentState(canRequestAds: can, privacyStatusKnown: false);
    }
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
