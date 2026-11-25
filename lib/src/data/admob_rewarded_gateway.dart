import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'rewarded_ad.dart';
import 'rewarded_show_latch.dart';

/// معرّف وحدة الإعلان المكافأ. debug: وحدة Google التجريبية الرسمية لأندرويد
/// (developers.google.com/admob/android/test-ads). release: من --dart-define
/// ADMOB_REWARDED_UNIT_ID فقط، وبلا قيمة تكون النتيجة «غير متاح» (لا معرّف مخترع).
const _testRewardedUnit = 'ca-app-pub-3940256099942544/5224354917';
const _releaseUnit = String.fromEnvironment('ADMOB_REWARDED_UNIT_ID');

String get _unitId => kDebugMode ? _testRewardedUnit : _releaseUnit;

/// هل يوجد معرّف وحدة (تجريبي في debug، أو من --dart-define في release).
bool get admobRewardedUnitConfigured => _unitId.isNotEmpty;

/// بوابة AdMob الحقيقية. لا تُهيّئ SDK عند الإقلاع: التهيئة كسولة عند أول طلب مكافأة.
/// لا تُفعَّل في البناءات الإنتاجية بلا معرّفات حقيقية (تبقى «غير متاح»).
class AdMobRewardedGateway implements RewardedAdGateway {
  Future<void>? _init;

  @override
  Future<PreparedRewardedAd?> prepare() async {
    final unit = _unitId;
    if (unit.isEmpty) return null;
    _init ??= MobileAds.instance.initialize().then((_) {});
    await _init;
    final c = Completer<RewardedAd?>();
    await RewardedAd.load(
      adUnitId: unit,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) => c.complete(ad),
        onAdFailedToLoad: (e) =>
            c.completeError(StateError('load failed ${e.code}')),
      ),
    );
    return _Prepared(await c.future);
  }
}

class _Prepared implements PreparedRewardedAd {
  _Prepared(this._ad);
  final RewardedAd? _ad;
  bool _shown = false;

  @override
  Future<RewardedAdOutcome> show({required void Function() onEarned}) {
    final ad = _ad;
    if (ad == null) return Future.value(RewardedAdOutcome.failed);
    _shown = true;
    final latch = RewardedShowLatch(onEarned: onEarned, disposeAd: ad.dispose);
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (_) => latch.onDismissed(),
      onAdFailedToShowFullScreenContent: (_, _) => latch.onFailedToShow(),
    );
    // رمي متزامن أو فشل غير متزامن من show = لا عرض: failed وتحرير فوري (لا انتظار
    // سقف 15 دقيقة ولا خطأ غير ملتقط). غير مختبر على SDK حقيقي (النوع نهائي في الإضافة).
    try {
      ad
          .show(onUserEarnedReward: (_, _) => latch.onUserEarned())
          .catchError((Object _) => latch.onFailedToShow());
    } catch (_) {
      latch.onFailedToShow();
    }
    return latch.outcome;
  }

  @override
  void dispose() {
    if (!_shown) _ad?.dispose();
  }
}
