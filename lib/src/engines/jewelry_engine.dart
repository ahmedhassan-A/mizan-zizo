import 'package:decimal/decimal.dart';

import '../core/money/money.dart';

/// نوع المصنعية: جنيه للجرام أو نسبة من قيمة الذهب (7.7).
enum MakingMode { perGram, percent }

class JewelryInvoice {
  const JewelryInvoice({
    required this.rawGoldEgp,
    required this.makingEgp,
    required this.vatEgp,
    required this.buyTotalEgp,
    this.scrapSellEgp,
    this.lossVsInvoiceEgp,
    this.lossPct,
  });

  /// قيمة الذهب الخام = الوزن × سعر الجرام الخام للعيار.
  final Decimal rawGoldEgp;

  /// المصنعية (بالجرام أو بالنسبة).
  final Decimal makingEgp;

  /// الضريبة = المصنعية × نسبة القيمة المضافة/100 — على المصنعية فقط.
  final Decimal vatEgp;

  /// الإجمالي «لو هتشتري» = الخام + المصنعية + الضريبة.
  final Decimal buyTotalEgp;

  /// «لو هتبيع كسر» = الوزن × سعر بيع الكسر للجرام؛ null عند إخفائه بالقِدم.
  final Decimal? scrapSellEgp;

  /// الخسارة مقابل الفاتورة = الإجمالي − بيع الكسر.
  final Decimal? lossVsInvoiceEgp;
  final Decimal? lossPct;
}

/// حاسبة المشغولات — الفصلان 11.4 و7.7. دالة نقية؛ الاستثناء الوحيد لقاعدة
/// «الخادم مرجع» لأنها معاينة موسومة «تقديري» لا تُحفظ.
class JewelryEngine {
  const JewelryEngine();

  JewelryInvoice invoice({
    required Decimal weightGrams,
    required Decimal rawGramPriceEgp,
    required MakingMode makingMode,
    required Decimal makingValue,
    required Decimal vatPct,
    Decimal? scrapSellGramPriceEgp,
  }) {
    final raw = weightGrams * rawGramPriceEgp;
    final making = makingMode == MakingMode.perGram
        ? weightGrams * makingValue
        : (raw * makingValue / hundred).toDecimal(scaleOnInfinitePrecision: 28);
    final vat = (making * vatPct / hundred).toDecimal(scaleOnInfinitePrecision: 28);
    final buyTotal = raw + making + vat;

    Decimal? scrapSell;
    Decimal? loss;
    Decimal? lossPct;
    if (scrapSellGramPriceEgp != null) {
      scrapSell = weightGrams * scrapSellGramPriceEgp;
      loss = buyTotal - scrapSell;
      lossPct = buyTotal == zero ? null : safeDiv(loss * hundred, buyTotal);
    }

    return JewelryInvoice(
      rawGoldEgp: raw,
      makingEgp: making,
      vatEgp: vat,
      buyTotalEgp: buyTotal,
      scrapSellEgp: scrapSell,
      lossVsInvoiceEgp: loss,
      lossPct: lossPct,
    );
  }
}

/// صف مقارنة عيارات (11.5): نفس الوزن على كل عيار.
class KaratComparisonRow {
  const KaratComparisonRow({
    required this.karat,
    required this.gramPriceEgp,
    required this.valueEgp,
    required this.isCheapest,
    required this.isPriciest,
  });

  final int karat;
  final Decimal gramPriceEgp;
  final Decimal valueEgp;
  final bool isCheapest;
  final bool isPriciest;
}

List<KaratComparisonRow> compareKarats({
  required Decimal weightGrams,
  required Map<int, Decimal> rawGramPriceByKarat,
}) {
  final entries = rawGramPriceByKarat.entries.toList();
  if (entries.isEmpty) return const [];
  final prices = entries.map((e) => e.value).toList();
  final min = prices.reduce((a, b) => a < b ? a : b);
  final max = prices.reduce((a, b) => a > b ? a : b);
  return [
    for (final e in entries)
      KaratComparisonRow(
        karat: e.key,
        gramPriceEgp: e.value,
        valueEgp: weightGrams * e.value,
        isCheapest: e.value == min,
        isPriciest: e.value == max,
      ),
  ];
}
