import 'package:decimal/decimal.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';

import '../pricing/derive.dart';
import '../pricing/models.dart';
import '../pricing/provider.dart';
import 'local_price_history.dart';

/// مزود البقعة: الافتراضي حتمي تجريبي موسوم «بيانات تجريبية» للاختبارات والتطوير
/// (10.1)؛ التطبيق الحقيقي يستبدله في main.dart بـ LiveWithCacheProvider
/// (gold-api.com للمعادن + Frankfurter v2 للعملات — مجانيان بلا مفتاح، موسومان
/// «عالمي مشتق» بصدق). ممنوع عرض «سوق عالمي» كاذب أو «محلي» غير مرخص (R4).
final spotProviderProvider = Provider<SpotProvider>((ref) => MockProvider());

final pricingConfigProvider = Provider<PricingConfig>((ref) => PricingConfig.defaults);

/// لوحة الأسعار الحية (أو التجريبية الموسومة).
final priceBoardProvider = FutureProvider<PriceBoard>((ref) async {
  final provider = ref.watch(spotProviderProvider);
  final config = ref.watch(pricingConfigProvider);
  final spot = await provider.fetch();
  // إغلاق أمس من السجل المحلي؛ بلا إغلاق (أول يوم، أو لا لقطة أمس) تُعرض نسب التغير «—» (9.8).
  Map<String, Decimal> prev = const <String, Decimal>{};
  try {
    prev = ref.read(priceHistoryRecorderProvider)?.previousCloseMap() ?? prev;
  } catch (_) {
    // فشل قراءة السجل = «—» صادقة لا نسبة مخترعة.
  }
  final board = PriceDeriver(config).derive(spot, prevCloseEgp: prev);
  try {
    ref.read(priceHistoryRecorderProvider)?.record(board);
  } catch (_) {
    // فشل التسجيل لا يعطّل عرض الأسعار؛ السجل يفوّت اللقطة فقط (ويبقى «مفيش بيانات» صادقًا).
  }
  return board;
});

/// ساعة القِدم المحلية: وقت الجهاز الحالي، تتحدث بدقيقة محلية وعند العودة من الخلفية.
/// لا علاقة لها بالشبكة: لا تجلب أسعارًا، وحدود المزود والتراجع كما هي.
class FreshnessClock extends Notifier<DateTime> {
  Timer? _timer;

  @override
  DateTime build() {
    ref.onDispose(() => _timer?.cancel());
    return mizanNow();
  }

  void touch() => state = mizanNow();

  void startTicker() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => touch());
  }
}

final freshnessClockProvider = NotifierProvider<FreshnessClock, DateTime>(FreshnessClock.new);

/// مدة فتح «قارن» بالمكافأة الإعلانية المعتمدة: 12 ساعة بالضبط (19.10أ، اعتماد
/// المالك 22 نوفمبر 01:13). يحسبها الخادم سلطويًّا عند ربط منصة الإعلانات؛ هذا
/// الثابت مرآة محلية للعرض والاختبار فقط، لا مصدر منح.
const kCompareUnlockWindow = Duration(hours: 12);

/// لحظة انتهاء فتح «قارن» كما يمنحها مسار الاستحقاق الحقيقي (RewardUnlock خادمي:
/// userId، منحت في، تنتهي في). لا يوجد اليوم أي مسار إنتاجي يكتبها — منصة الإعلانات
/// غير مربوطة، فلا مشاهدة مفبركة ولا فتح محلي. الاختبارات تستخدم grantUntil.
class CompareUnlockEndsAt extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  /// لا يستدعيها إلا مسار الاستحقاق الحقيقي (والاختبارات).
  void grantUntil(DateTime endsAt) => state = endsAt;
}

final compareUnlockEndsAtProvider =
    NotifierProvider<CompareUnlockEndsAt, DateTime?>(CompareUnlockEndsAt.new);

/// فتح «قارن» محسوب من لحظة الانتهاء فوق ساعة الحداثة: تنتهي المهلة آليًّا في
/// لحظتها (الوصول للحظة الانتهاء = قفل)، وتنعكس على الشاشة بلا إعادة تشغيل.
final compareUnlockProvider = Provider<bool>((ref) {
  final endsAt = ref.watch(compareUnlockEndsAtProvider);
  if (endsAt == null) return false;
  return ref.watch(freshnessClockProvider).isBefore(endsAt);
});

/// تفعيل المؤقت المحلي الدوري (يُفعَّل في التطبيق الحقيقي فقط؛ الاختبارات تستدعي touch()).
final freshnessTickerEnabledProvider = Provider<bool>((ref) => false);

/// لوحة الأسعار كما تُعرض: مستوى القِدم يتبع عمر capturedAt الحالي، فلا «حديث» فوق بيانات قديمة.
final freshBoardProvider = Provider<AsyncValue<PriceBoard>>((ref) {
  final now = ref.watch(freshnessClockProvider);
  final raw = ref.watch(priceBoardProvider);
  // الوقت الأحدث: لا نرجع للوراء لو الساعة المخزنة أقدم من لحظة اشتقاق اللوحة.
  final effective = mizanNow().isAfter(now) ? mizanNow() : now;
  return raw.whenData((b) => b.withAgeAt(effective));
});
