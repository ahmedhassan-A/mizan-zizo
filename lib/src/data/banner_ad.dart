import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import 'ad_consent.dart';

/// وحدة البانر التجريبية الرسمية من Google (debug)؛ release/profile: من --dart-define
/// ADMOB_BANNER_UNIT_ID فقط، وبلا قيمة لا يظهر شيء. لا معرّف حي في الكود.
const _testBannerUnit = 'ca-app-pub-3940256099942544/6300978111';
const _releaseBannerUnit = String.fromEnvironment('ADMOB_BANNER_UNIT_ID');

String get _bannerUnitId => kDebugMode ? _testBannerUnit : _releaseBannerUnit;

bool get admobBannerUnitConfigured => _bannerUnitId.isNotEmpty;

/// يحمّل بانرًا ويعيد ودجته عند النجاح، أو null (فشل/لا وحدة).
abstract class BannerGateway {
  Future<BannerHandle?> load(double width);
}

abstract class BannerHandle {
  Widget get widget;
  double get height;
  void dispose();
}

class AdMobBannerGateway implements BannerGateway {
  Future<void>? _init;

  @override
  Future<BannerHandle?> load(double width) async {
    final unit = _bannerUnitId;
    if (unit.isEmpty) return null;
    _init ??= MobileAds.instance.initialize().then((_) {});
    await _init;
    final size = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width.truncate());
    if (size == null) return null;
    final loaded = ValueNotifier<bool?>(null);
    final ad = BannerAd(
      adUnitId: unit,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) => loaded.value = true,
        onAdFailedToLoad: (a, _) {
          a.dispose();
          loaded.value = false;
        },
      ),
    );
    await ad.load();
    if (loaded.value == false) return null;
    return _AdMobHandle(ad, size.height.toDouble());
  }
}

class _AdMobHandle implements BannerHandle {
  _AdMobHandle(this._ad, this.height);
  final BannerAd _ad;
  @override
  final double height;
  @override
  Widget get widget => AdWidget(ad: _ad);
  @override
  void dispose() => _ad.dispose();
}

/// null = لا بانر في هذا البناء.
final bannerGatewayProvider = Provider<BannerGateway?>((_) => null);
final bannerConsentGateProvider = Provider<AdConsentGate?>((_) => null);

/// بانر رفيع: يظهر فقط حيث يوضع (الأسعار، المزيد)، وبعد موافقة المستخدم،
/// ولا يحجز مساحة إلا بعد نجاح التحميل فعلًا. بلا وحدة/موافقة/نجاح: لا شيء.
class SlimBanner extends ConsumerStatefulWidget {
  const SlimBanner({super.key});

  @override
  ConsumerState<SlimBanner> createState() => _SlimBannerState();
}

class _SlimBannerState extends ConsumerState<SlimBanner> {
  BannerHandle? _handle;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    final gw = ref.read(bannerGatewayProvider);
    final gate = ref.read(bannerConsentGateProvider);
    if (gw == null || gate == null) return;
    _started = true;
    final width = MediaQuery.sizeOf(context).width - 32;
    () async {
      try {
        if (!await gate.canRequestAds()) return;
        final h = await gw.load(width);
        if (!mounted) {
          h?.dispose();
          return;
        }
        setState(() => _handle = h);
      } catch (_) {}
    }();
  }

  @override
  void dispose() {
    _handle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = _handle;
    if (h == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ExcludeSemantics(child: SizedBox(height: h.height, child: h.widget)),
    );
  }
}
