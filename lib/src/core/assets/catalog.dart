import 'package:decimal/decimal.dart';

import '../ui_lang.dart';

/// كتالوج الأصول الخمسة عشر — الفصل 9.1.
/// الكتالوج ثابت في الكود، والرموز معرفات دائمة؛ لا أصل سادس عشر إلا بقرار مالك.
enum AssetKind { goldGram, silverGram, goldPiece, currency }

class AssetDef {
  const AssetDef({
    required this.code,
    required this.nameAr,
    required this.kind,
    required this.displayDecimals,
    this.karat,
    this.purity,
    this.pieceGrams,
    this.pieceKarat,
  });

  final String code;
  final String nameAr;
  final AssetKind kind;
  final int displayDecimals;

  /// عيار الذهب (24/21/18/14) للجرامات الذهبية.
  final int? karat;

  /// نقاء الفضة من 1000 (999/925/800).
  final int? purity;

  /// وزن القطعة بالجرامات (للقطع).
  final Decimal? pieceGrams;

  /// عيار القطعة (جنيه الذهب عيار 21).
  final int? pieceKarat;

  bool get isMetal => kind != AssetKind.currency;

  /// اسم العرض بلغة الواجهة الحالية. الرمز [code] هو المعرّف الدائم، لا الاسم.
  String get label => UiLang.english ? (kAssetNamesEn[code] ?? nameAr) : nameAr;
}

const kAssetNamesEn = <String, String>{
  'GOLD_24': 'Gold 24k',
  'GOLD_21': 'Gold 21k',
  'GOLD_18': 'Gold 18k',
  'GOLD_14': 'Gold 14k',
  'GOLD_POUND': 'Gold pound',
  'GOLD_OUNCE': 'Gold ounce',
  'SILVER_999': 'Silver 999',
  'SILVER_925': 'Silver 925',
  'SILVER_800': 'Silver 800',
  'USD': 'US dollar',
  'EUR': 'Euro',
  'SAR': 'Saudi riyal',
  'GBP': 'British pound',
  'AED': 'UAE dirham',
  'KWD': 'Kuwaiti dinar',
};

const kAssets = <AssetDef>[
  AssetDef(code: 'GOLD_24', nameAr: 'ذهب عيار 24', kind: AssetKind.goldGram, displayDecimals: 0, karat: 24),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'GOLD_21', nameAr: 'ذهب عيار 21', kind: AssetKind.goldGram, displayDecimals: 0, karat: 21),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'GOLD_18', nameAr: 'ذهب عيار 18', kind: AssetKind.goldGram, displayDecimals: 0, karat: 18),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'GOLD_14', nameAr: 'ذهب عيار 14', kind: AssetKind.goldGram, displayDecimals: 0, karat: 14),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(
    code: 'GOLD_POUND',
    nameAr: 'جنيه الذهب',  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
    kind: AssetKind.goldPiece,
    displayDecimals: 0,
    pieceGrams: null, // يُملأ أدناه عبر ثابت
    pieceKarat: 21,
  ),
  AssetDef(
    code: 'GOLD_OUNCE',
    nameAr: 'أوقية الذهب',  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
    kind: AssetKind.goldPiece,
    displayDecimals: 0,
    pieceGrams: null,
    pieceKarat: 24,
  ),
  AssetDef(code: 'SILVER_999', nameAr: 'فضة 999', kind: AssetKind.silverGram, displayDecimals: 2, purity: 999),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'SILVER_925', nameAr: 'فضة 925', kind: AssetKind.silverGram, displayDecimals: 2, purity: 925),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'SILVER_800', nameAr: 'فضة 800', kind: AssetKind.silverGram, displayDecimals: 2, purity: 800),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'USD', nameAr: 'دولار أمريكي', kind: AssetKind.currency, displayDecimals: 2),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'EUR', nameAr: 'يورو', kind: AssetKind.currency, displayDecimals: 2),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'SAR', nameAr: 'ريال سعودي', kind: AssetKind.currency, displayDecimals: 2),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'GBP', nameAr: 'جنيه إسترليني', kind: AssetKind.currency, displayDecimals: 2),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'AED', nameAr: 'درهم إماراتي', kind: AssetKind.currency, displayDecimals: 2),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
  AssetDef(code: 'KWD', nameAr: 'دينار كويتي', kind: AssetKind.currency, displayDecimals: 2),  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
];

final Map<String, AssetDef> kAssetByCode = {for (final a in kAssets) a.code: a};

/// الثوابت والتحويلات الدقيقة — الفصل 9.2.
class AssetConstants {
  /// وزن الأوقية الترويسية بالجرامات.
  static final troyOunceGrams = Decimal.parse('31.1034768');

  /// جنيه الذهب: 8 جرامات من عيار 21.
  static final goldPoundGrams = Decimal.fromInt(8);

  /// معامل العيار: K مقسومًا على 24.
  static Decimal karatFactor(int karat) => (Decimal.fromInt(karat) / Decimal.fromInt(24)).toDecimal(scaleOnInfinitePrecision: 28);

  /// نقاء الفضة: F ÷ 1000.
  static Decimal purityFactor(int purity) => (Decimal.fromInt(purity) / Decimal.fromInt(1000)).toDecimal(scaleOnInfinitePrecision: 28);

  /// وزن القطعة بالجرامات لأصل قطعة.
  static Decimal pieceGramsOf(String code) {
    switch (code) {
      case 'GOLD_POUND':
        return goldPoundGrams;
      case 'GOLD_OUNCE':
        return troyOunceGrams;
      default:
        throw ArgumentError('ليس أصل قطعة: $code');  // l10n-ok: Arabic asset-name DATA; English twin in kAssetNamesEn via AssetDef.label
    }
  }
}

/// العيارات الأربعة لحاسبة المشغولات (11.4) ومقارنة العيارات (11.5).
const kJewelryKarats = [24, 21, 18, 14];

/// نقاوات الفضة لحقول الزكاة (7.6).
const kZakatSilverPurities = [999, 925, 800];
