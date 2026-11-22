import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
