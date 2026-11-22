import 'package:decimal/decimal.dart';

/// نتيجة «قارن بين تاريخين» (19.10أ): ماضٍ موثق لا توقع، بلا أي كلمة «كان الأفضل».
class CompareResult {
  const CompareResult({
    required this.startPrice,
    required this.endPrice,
    required this.diffEgp,
    required this.changePct,
    this.weightEffectEgp,
  });

  final Decimal startPrice;
  final Decimal endPrice;

  /// الفرق بالجنيه (نهاية - بداية)؛ سالب يعني هبوطًا.
  final Decimal diffEgp;

  /// نسبة التغير؛ null لو سعر البداية صفر.
  final Decimal? changePct;

  /// أثر الفرق على وزن اختياري بالجرامات.
  final Decimal? weightEffectEgp;

  bool get rose => diffEgp > Decimal.zero;
}

/// محرك المقارنة النقي: يعمل فقط على لقطتين موثوقتين مُدخلتين له،
/// ولا يعرف شيئًا عن مصدرهما — منع الاختلاق مسؤولية المصدر.
CompareResult comparePrices({
  required Decimal startPrice,
  required Decimal endPrice,
  Decimal? weightGrams,
}) {
  final diff = endPrice - startPrice;
  final pct = startPrice == Decimal.zero
      ? null
      : ((diff / startPrice).toDecimal(scaleOnInfinitePrecision: 28) * Decimal.fromInt(100));
  final effect = weightGrams == null ? null : diff * weightGrams;
  return CompareResult(
    startPrice: startPrice,
    endPrice: endPrice,
    diffEgp: diff,
    changePct: pct,
    weightEffectEgp: effect,
  );
}
