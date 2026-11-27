import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../core/clock.dart';
import 'ad_consent.dart';
import 'interstitial_policy.dart';

/// وحدة البيني التجريبية الرسمية من Google (debug)؛ release/profile: من --dart-define
/// ADMOB_INTERSTITIAL_UNIT_ID فقط، وبلا قيمة لا يظهر إعلان. لا معرّف حي في الكود.
const _testInterstitialUnit = 'ca-app-pub-3940256099942544/1033173712';
const _releaseInterstitialUnit = String.fromEnvironment(
  'ADMOB_INTERSTITIAL_UNIT_ID',
);

String get _interstitialUnitId =>
    kDebugMode ? _testInterstitialUnit : _releaseInterstitialUnit;

bool get admobInterstitialUnitConfigured => _interstitialUnitId.isNotEmpty;

/// حدّ رقيق لتحميل وعرض إعلان بيني واحد. true = عُرض فعلًا.
abstract class InterstitialGateway {
  Future<bool> loadAndShow();
}

class AdMobInterstitialGateway implements InterstitialGateway {
  Future<void>? _init;

  @override
  Future<bool> loadAndShow() async {
    final unit = _interstitialUnitId;
    if (unit.isEmpty) return false;
    _init ??= MobileAds.instance.initialize().then((_) {});
    await _init;
    final loaded = Completer<InterstitialAd?>();
    await InterstitialAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: loaded.complete,
        onAdFailedToLoad: (_) => loaded.complete(null),
      ),
    );
    final ad = await loaded.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => null,
    );
    if (ad == null) return false;
    final done = Completer<bool>();
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (a) {
        a.dispose();
        if (!done.isCompleted) done.complete(true);
      },
      onAdFailedToShowFullScreenContent: (a, _) {
        a.dispose();
        if (!done.isCompleted) done.complete(false);
      },
    );
    try {
      await ad.show();
    } catch (_) {
      ad.dispose();
      return false;
    }
    return done.future.timeout(
      const Duration(minutes: 5),
      onTimeout: () => true,
    );
  }
}

/// null = لا بيني في هذا البناء.
final interstitialGatewayProvider = Provider<InterstitialGateway?>((_) => null);

/// بوابة الموافقة نفسها المستخدمة للمكافأة؛ null = لا موافقة = لا إعلان.
final interstitialConsentGateProvider = Provider<AdConsentGate?>((_) => null);

/// يقرر متى يظهر البيني: فقط عند فاصل طبيعي (خروج المستخدم من صفحة أصل)،
/// بعد 6 أفعال ذات معنى، وبعد 3 دقائق من فتح التطبيق، وبفاصل 15 دقيقة، وبحد أقصى 3 في الجلسة.
/// لا يظهر أثناء إدخال بيانات أو الزكاة أو الاسترجاع أو الدخول (لا تُستدعى منها).
class InterstitialController {
  InterstitialController(
    this._gateway,
    this._gate, {
    InterstitialPolicy? policy,
    DateTime Function()? now,
  }) : _now = now ?? mizanNow,
       _policy =
           policy ??
           InterstitialPolicy(
             sessionStart: (now ?? mizanNow)(),
             minGap: const Duration(minutes: 15),
             minActions: 6,
           );

  final InterstitialGateway? _gateway;
  final AdConsentGate? _gate;
  final InterstitialPolicy _policy;
  final DateTime Function() _now;
  bool _busy = false;

  void noteAction() => _policy.recordAction();

  /// يُستدعى عند فاصل طبيعي. يرجع true لو عُرض إعلان.
  Future<bool> maybeShowAtBreak() async {
    final g = _gateway, gate = _gate;
    if (g == null || gate == null || _busy) return false;
    if (!_policy.canShow(_now(), AdContext.naturalBreak)) return false;
    _busy = true;
    try {
      if (!await gate.canRequestNow()) return false;
      final shown = await g.loadAndShow();
      if (shown) _policy.recordShown(_now());
      return shown;
    } catch (_) {
      return false;
    } finally {
      _busy = false;
    }
  }
}

final interstitialControllerProvider = Provider<InterstitialController>(
  (ref) => InterstitialController(
    ref.watch(interstitialGatewayProvider),
    ref.watch(interstitialConsentGateProvider),
  ),
);
