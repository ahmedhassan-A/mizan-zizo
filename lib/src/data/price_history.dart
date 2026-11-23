import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../pricing/models.dart';

/// سعر موثوق في تاريخ معيّن لأداة «قارن بين تاريخين» (19.10أ).
class DatedPrice {
  const DatedPrice({
    required this.date,
    required this.priceEgpPerGram,
    required this.stamp,
    required this.capturedAt,
    this.fxAsOf,
  });

  final DateTime date;
  final Decimal priceEgpPerGram;
  final SourceStamp stamp;
  final DateTime capturedAt;

  /// تاريخ مرجع سعر الصرف المستخدم في السعر العالمي (يظهر بجانب الختم؛ null لو غير معروف أو غير عالمي).
  /// أي مصدر تاريخي مستقبلي لازم يخزّن هذا التاريخ مع كل نقطة، وإلا يُترك null ولا يُخترع.
  final DateTime? fxAsOf;
}

/// مصدر التاريخ السعري الموثوق. القاعدة المعتمدة: تاريخ بلا لقطة موثوقة
/// يُرفض برسالة «مفيش بيانات للتاريخ ده» — لا تقريب ولا اختراع سلسلة تاريخية.
abstract class PriceHistorySource {
  /// يرجع اللقطة الموثوقة للتاريخ المطلوب، أو null إن لم توجد.
  Future<DatedPrice?> priceOn(String assetCode, DateTime date);

  /// أقدم وأحدث تاريخ موثوق متاح، لو وُجد — لتقييد منتقي التاريخ.
  Future<(DateTime, DateTime)?> trustedRange(String assetCode);

  /// كل اللقطات الموثوقة المسجلة للأصل، من الأقدم للأحدث، يومًا بيوم. لا تعبئة ولا استيفاء.
  Future<List<DatedPrice>> series(String assetCode);
}

/// الوضع الحالي بصدق: مصدر الأسعار الحي مربوط في التطبيق (LiveWithCacheProvider في
/// main.dart) والتاريخ الموثوق يتراكم من لقطاته الموسومة منذ أول تشغيل؛ قبل أن
/// يتراكم يرجع كل تاريخ null وتعرض الأداة حالة «مفيش بيانات» بدل تركيب أسعار.
/// مصدر السوق المحلي المرخص توسعة مشروطة محجوزة للمالك (R4)، لا بديل عنه هنا.
class EmptyPriceHistory implements PriceHistorySource {
  const EmptyPriceHistory();

  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async => null;

  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async => null;

  @override
  Future<List<DatedPrice>> series(String assetCode) async => const [];
}

final priceHistoryProvider = Provider<PriceHistorySource>((ref) => const EmptyPriceHistory());

// حالة فتح «قارن» بالمكافأة الإعلانية (12 ساعة، 19.10أ) تعيش في pricing_service.dart
// بجوار ساعة الحداثة حتى تنتهي المهلة آليًّا على الشاشة بلا إعادة تشغيل.
