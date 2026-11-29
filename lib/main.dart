import 'src/data/google_id_token.dart';
import 'dart:async';
import 'src/data/supabase_pricing_config_source.dart';
import 'src/data/banner_ad.dart';
import 'src/data/interstitial_ad.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'src/features/admin/admin_status_screen.dart';
import 'src/data/push_service.dart';
import 'src/data/push_display.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'src/app.dart';
import 'src/data/auth_callback.dart';
import 'src/data/gold_ohlc.dart';
import 'src/data/auth_gateway.dart';
import 'src/data/auth_state.dart';
import 'src/data/local_price_history.dart';
import 'src/data/price_history.dart';
import 'src/data/pricing_service.dart';
import 'src/pricing/derive.dart' show PricingConfig;
import 'src/data/supabase_config.dart';
import 'src/data/supabase_remote_store.dart';
import 'src/data/secure_session_storage.dart';
import 'src/data/secure_pkce_storage.dart';
import 'src/data/admob_rewarded_gateway.dart';
import 'src/data/ad_consent.dart';
import 'src/data/rewarded_ad.dart';
import 'src/data/sync_engine.dart';
import 'src/data/sync_providers.dart';
import 'src/pricing/live_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // أول إطار فورًا (نفس خلفية وسبيكة شاشة الإقلاع الأصلية) قبل أي انتظار للتهيئة: لا شاشة بيضاء ولا فراغ.
  runApp(const _BootSplash());
  AuthGateway? gateway;
  RemoteStore? remote;
  GoldOhlcSource? ohlc;
  if (supabaseConfigured) {
    await Supabase.initialize(
      url: kSupabaseUrl,
      publishableKey: kSupabasePublishableKey,
      authOptions: FlutterAuthClientOptions(
        localStorage: SecureSessionStorage(
          persistSessionKey: supabaseSessionKey(kSupabaseUrl),
        ),
        // لا قبول لأي رابط إلا رابط الاستعادة بنمط PKCE (code فقط): رفض التوكنات الخام يمنع تثبيت جلسة مهاجم.
        detectSessionInUriPredicate: guardedAuthCallbackPredicate,
        // مُثبِّت PKCE في Keystore بدل SharedPreferences الافتراضي (بند audit؛ غير مُتحقَّق على جهاز).
        pkceAsyncStorage: SecurePkceStorage(),
      ),
    );
    gateway = SupabaseAuthGateway(Supabase.instance.client,
        googleIdToken: kGoogleWebClientId.isEmpty ? null : googleIdTokenFromDevice);
    remote = SupabaseRemoteStore(Supabase.instance.client);
    ohlc = SupabaseGoldOhlcSource(Supabase.instance.client);
  }
  final dir = await getApplicationDocumentsDirectory();
  final history = LocalPriceHistory.openAt(p.join(dir.path, 'mizan_prices.db'));
  if (supabaseConfigured) {
    // تنظيف توكن إشعارات متبقٍ من خروج سابق فشل فيه الحذف (لا يحتاج جلسة).
    final pushStore = SupabasePushTokenStore(Supabase.instance.client);
    unawaited(retryPendingPushCleanup(pushStore).then((_) {
      if (Supabase.instance.client.auth.currentSession != null) return pushHeartbeat(FirebasePushGateway(), pushStore);
    }));
  }
  final container = ProviderContainer(
    overrides: [
      freshnessTickerEnabledProvider.overrideWithValue(true),
      // SDK الإعلانات: كسول (لا تهيئة عند الإقلاع) ويبقى «غير متاح» في release بلا معرّف وحدة حقيقي.
      adConsentPlatformProvider.overrideWithValue((admobRewardedUnitConfigured || admobInterstitialUnitConfigured || admobBannerUnitConfigured) ? UmpAdConsentPlatform() : null),
      rewardedAdGatewayProvider.overrideWith((ref) => ConsentGatedRewardedGateway(
            inner: AdMobRewardedGateway(),
            gate: FnAdConsentGate(
              () => ref.read(adConsentProvider.notifier).canRequestAds(),
              () => ref.read(adConsentProvider.notifier).canRequestNow(),
            ),
            configured: () => admobRewardedUnitConfigured,
          )),
      pricingBaseConfigProvider.overrideWithValue(PricingConfig.dealerEstimate),
      if (supabaseConfigured) pricingConfigSourceProvider.overrideWithValue(SupabasePricingConfigSource(Supabase.instance.client)),
      if (admobInterstitialUnitConfigured) ...[
        interstitialGatewayProvider.overrideWithValue(AdMobInterstitialGateway()),
        interstitialConsentGateProvider.overrideWith((ref) => FnAdConsentGate(
              () => ref.read(adConsentProvider.notifier).canRequestAds(),
              () => ref.read(adConsentProvider.notifier).canRequestNow(),
            )),
      ],
      if (admobBannerUnitConfigured) ...[
        bannerGatewayProvider.overrideWithValue(AdMobBannerGateway()),
        bannerConsentGateProvider.overrideWith((ref) => FnAdConsentGate(
              () => ref.read(adConsentProvider.notifier).canRequestAds(),
              () => ref.read(adConsentProvider.notifier).canRequestNow(),
            )),
      ],
      priceHistoryRecorderProvider.overrideWithValue(history),
      priceHistoryProvider.overrideWithValue(history),
      authGatewayProvider.overrideWithValue(gateway),
      accountDeleterProvider.overrideWithValue(gateway is AccountDeleter ? gateway as AccountDeleter : null),
      remoteStoreProvider.overrideWithValue(remote),
      goldOhlcSourceProvider.overrideWithValue(ohlc),
      signOutHooksProvider.overrideWith((ref) => [() => ref.read(pushUnregisterProvider)()]),
      pushGatewayProvider.overrideWithValue(supabaseConfigured ? FirebasePushGateway() : null),
      pushTokenStoreProvider.overrideWithValue(supabaseConfigured ? SupabasePushTokenStore(Supabase.instance.client) : null),
      adminRoleCheckerProvider.overrideWithValue(supabaseConfigured ? SupabaseAdminRoleChecker(Supabase.instance.client) : null),
      spotProviderProvider.overrideWithValue(
          LiveWithCacheProvider(live: LiveSpotProvider(), cache: PrefsSpotCache())),
    ],
  );
  // تحديث موافقة الإعلانات عند كل إقلاع (يُتجاهل تمامًا بلا معرّف وحدة).
  unawaited(container.read(adConsentProvider.notifier).start());
  if (supabaseConfigured) {
    // رسائل تأكيد التوكن (بيانات فقط) مع تحقق المستلم على الجهاز؛ التأكيد والتطبيق في المقدمة فقط.
    unawaited(container.read(pushListenerProvider)());
    unawaited(registerPushBackground());
    // نقر الإشعار → صفحة الأصل (الحمولة تُتحقق بكتالوج الأصول؛ أي شيء آخر يُتجاهل).
    void go(String? payload) {
      final code = tapTargetAsset(payload);
      if (code != null) container.read(appRouterProvider).go('/prices/$code');
    }
    unawaited(LocalNoticeSink.init(onTap: (r) => go(r.payload)).then((_) => LocalNoticeSink.launchPayload()).then(go).catchError((_) {}));
    // علامة الحساب لعزل المستلم في الخلفية: تتبع حالة الدخول (الدخول يكتب، غيره يمسح).
    container.listen(authProvider, (prev, next) {
      // خروج/حذف/انتهاء جلسة: نسحب أي إشعار معروض من الحساب السابق (الخطاف يغطي الخروج المقصود؛ هذا يغطي الانتهاء).
      if (prev?.status == AuthStatus.signedIn && next.status != AuthStatus.signedIn) unawaited(clearDisplayedNotices());
      unawaited(setPushUidMarker(next.status == AuthStatus.signedIn ? next.userId : null).catchError((_) {}));
    }, fireImmediately: true);
  }
  runApp(UncontrolledProviderScope(container: container, child: const MizanApp()));
}

/// شاشة إقلاع خفيفة تُرسم قبل تهيئة Supabase وقاعدة الأسعار، وتتطابق مع الشاشة الأصلية.
class _BootSplash extends StatelessWidget {
  const _BootSplash();

  @override
  Widget build(BuildContext context) {
    final dpr = WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF14110C),
        child: Center(
          child: Image.asset('assets/3d/ingots.png', width: 373 / dpr, height: 373 / dpr),
        ),
      ),
    );
  }
}
