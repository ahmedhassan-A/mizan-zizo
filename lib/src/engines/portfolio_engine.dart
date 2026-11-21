import 'package:decimal/decimal.dart';

import '../core/money/money.dart';

/// محرك المحفظة — الفصل 11.1. دوال نقية بدقة 28 خانة.
class PortfolioEngine {
  const PortfolioEngine();

  /// التكلفة الكلية = الوزن × سعر شراء الجرام (+ المصنعية المدفوعة إن وجدت).
  Decimal holdingCost({
    required Decimal grams,
    required Decimal unitCostEgpPerGram,
    Decimal? makingPaidEgp,
  }) =>
      grams * unitCostEgpPerGram + (makingPaidEgp ?? zero);

  /// القيمة التقديرية = الوزن × سعر «بيع الكسر» الحالي للجرام (تُوسم «تقديري»).
  Decimal estimatedValue({required Decimal grams, required Decimal scrapSellEgpPerGram}) =>
      grams * scrapSellEgpPerGram;

  /// الربح/الخسارة = القيمة التقديرية − التكلفة.
  Decimal pnl({required Decimal estimatedValue, required Decimal cost}) => estimatedValue - cost;

  /// نسبة الربح/الخسارة من التكلفة الكلية؛ بلا تكلفة مسجلة null («—»).
  Decimal? pnlPct({required Decimal pnl, required Decimal cost}) =>
      cost == zero ? null : safeDiv(pnl * hundred, cost);

  /// متوسط تكلفة الأصل على كل قطعه مرجحًا بالوزن.
  Decimal weightedAvgCost(List<({Decimal grams, Decimal unitCostEgpPerGram})> pieces) {
    var totalCost = zero;
    var totalGrams = zero;
    for (final p in pieces) {
      totalCost += p.grams * p.unitCostEgpPerGram;
      totalGrams += p.grams;
    }
    if (totalGrams == zero) return zero;
    return (totalCost / totalGrams).toDecimal(scaleOnInfinitePrecision: 28);
  }
}
