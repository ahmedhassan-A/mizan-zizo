import 'package:decimal/decimal.dart';

import '../core/money/money.dart';
import 'portfolio_engine.dart';

/// دفتر البيع الفعلي — الفصل 19.7 بشرط المالك «متخليش زحمة».
class SaleComputation {
  const SaleComputation({
    required this.grossEgp,
    required this.feesEgp,
    required this.costBasisEgp,
    required this.realizedProfitEgp,
    required this.remainingGrams,
    required this.closesHolding,
  });

  final Decimal grossEgp;
  final Decimal feesEgp;
  final Decimal costBasisEgp;

  /// الربح المحقق (يُخزن محسوبًا).
  final Decimal realizedProfitEgp;

  /// ما تبقى من القطعة بعد البيع الجزئي.
  final Decimal remainingGrams;

  /// بيع كلي يغلق القطعة (حذف ناعم).
  final bool closesHolding;
}

class SaleEngine {
  const SaleEngine();

  /// يحسب عملية بيع على قطعة قائمة.
  /// [holdingGrams] و[unitCostEgpPerGram] و[makingPaidEgp] للقطعة قبل البيع.
  SaleComputation sell({
    required Decimal holdingGrams,
    required Decimal unitCostEgpPerGram,
    Decimal? makingPaidEgp,
    required Decimal soldGrams,
    required Decimal grossEgp,
    Decimal? feesEgp,
  }) {
    if (soldGrams <= zero || soldGrams > holdingGrams) {
      throw ArgumentError('invalid-sale-quantity'); // diagnostic only: callers catch generically with localized text
    }
    // نصيب الكمية المباعة من التكلفة (تكلفة الجرام + نصيبها من المصنعية).
    final totalCost = const PortfolioEngine().holdingCost(
      grams: holdingGrams,
      unitCostEgpPerGram: unitCostEgpPerGram,
      makingPaidEgp: makingPaidEgp,
    );
    final costBasis = ((totalCost / holdingGrams).toDecimal(scaleOnInfinitePrecision: 28)) * soldGrams;
    final fees = feesEgp ?? zero;
    final profit = grossEgp - fees - costBasis;
    final remaining = holdingGrams - soldGrams;
    return SaleComputation(
      grossEgp: grossEgp,
      feesEgp: fees,
      costBasisEgp: costBasis,
      realizedProfitEgp: profit,
      remainingGrams: remaining,
      closesHolding: remaining == zero,
    );
  }
}
