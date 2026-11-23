import 'package:decimal/decimal.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';

import '../pricing/derive.dart';
import '../pricing/models.dart';
import '../pricing/provider.dart';
import 'local_price_history.dart';

/// مزود البقعة الحالي: حتمي تجريبي حتى يُختار مصدر حقيقي معتمد (10.1 و10.7).
/// عند غياب بيانات حقيقية: وسم صادق «تجريبي»؛ ممنوع عرض «سوق عالمي» كاذب.
final spotProviderProvider = Provider<SpotProvider>((ref) => MockProvider());

final pricingConfigProvider = Provider<PricingConfig>((ref) => PricingConfig.defaults);

/// لوحة الأسعار الحية (أو التجريبية الموسومة).
final priceBoardProvider = FutureProvider<PriceBoard>((ref) async {
  final provider = ref.watch(spotProviderProvider);
  final config = ref.watch(pricingConfigProvider);
  final spot = await provider.fetch();
  // لا تاريخ محفوظ بعد؛ بلا إغلاق سابق تُعرض نسب التغير «—» (9.8).
  final board = PriceDeriver(config).derive(spot, prevCloseEgp: const <String, Decimal>{});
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
