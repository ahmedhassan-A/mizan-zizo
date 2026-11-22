import 'package:decimal/decimal.dart';

import '../core/assets/catalog.dart';
import '../core/money/money.dart';

/// مدخلات الزكاة — الفصل 7.6: سبعة حقول أوزان + النقد.
class ZakatInputs {
  const ZakatInputs({
    this.goldGramsByKarat = const {},
    this.silverGramsByPurity = const {},
    this.cashEgp,
  });

  /// الوزن بالجرام لكل عيار (24/21/18/14).
  final Map<int, Decimal> goldGramsByKarat;

  /// الوزن بالجرام لكل نقاء (999/925/800).
  final Map<int, Decimal> silverGramsByPurity;

  /// النقد بالجنيه المصري.
  final Decimal? cashEgp;
}

class ZakatBagResult {
  const ZakatBagResult({
    required this.pureGrams,
    required this.nisabGrams,
    required this.reached,
    required this.valueEgp,
  });

  final Decimal pureGrams;
  final Decimal nisabGrams;
  final bool reached;
  final Decimal valueEgp;
}

class ZakatResult {
  const ZakatResult({
    required this.gold,
    required this.silver,
    required this.cashValueEgp,
    required this.cashNisabEgp,
    required this.cashReached,
    required this.totalWealthEgp,
    required this.zakatableEgp,
    required this.dueEgp,
    required this.reached,
    required this.nisabValueEgp,
  });

  /// المال الذي لم يدخل الحساب لأن نوعه لم يبلغ نصابه منفردًا.
  Decimal get excludedEgp => totalWealthEgp - zakatableEgp;

  /// الإجمالي بلغ قيمة النصاب لكن جزءًا منه (فضة لم تبلغ نصابها أو وعاء لم يبلغ)
  /// خارج الحساب: ضمّ الفضة مع غيرها غير محسوم فيُعلَّق الرقم للمراجعة.
  bool get hasExcludedWealthNote =>
      excludedEgp > Decimal.zero &&
      totalWealthEgp >= nisabValueEgp &&
      // فضة وحدها (بلا ذهب ولا نقد) لها قاعدتها المستقلة 595 جرامًا: لا مراجعة، بل «دون النصاب».
      (gold.valueEgp + cashValueEgp) > Decimal.zero;

  final ZakatBagResult gold;
  final ZakatBagResult silver;
  final Decimal cashValueEgp;

  /// نصاب النقد = قيمة نصاب الذهب بسعر السوق (11.3).
  final Decimal cashNisabEgp;
  final bool cashReached;
  final Decimal totalWealthEgp;

  /// المال الخاضع: وعاء الذهب والنقد إن بلغ نصابه، مضافًا إليه الفضة إن بلغت نصابها وحدها.
  final Decimal zakatableEgp;

  /// الزكاة = 2.5% من مجموع القيم الخاضعة.
  final Decimal dueEgp;
  final bool reached;

  /// قيمة النصاب الحالية بالجنيه (85 جم خالص × سعر الجرام).
  final Decimal nisabValueEgp;
}

/// محرك الزكاة — الفصل 11.3 والقواعد الشرعية المعتمدة في 7.6 و22.9.
///
/// النصاب المعتمد باعتماد المالك 22 نوفمبر 2026: 85 جرامًا من الذهب الخالص
/// (عيار 24) على نص إسلام ويب، والعيارات تُحوَّل بخالصها (الوزن × العيار ÷ 24).
/// قاعدتا الحلي والديون لم تُعتمدا بعد ولا مكان لهما هنا.
class ZakatEngine {
  /// إصدار طريقة الحساب. 1: كل نوع بنصابه وحده (النقد يُستبعد). 2: ضم الذهب والنقد بنصاب قيمة 85 جرام ذهب.
  static const methodVersion = 2;

  ZakatEngine({
    Decimal? nisabGoldGrams,
    Decimal? nisabSilverGrams,
    Decimal? zakatRatePct,
  })  : nisabGoldGrams = nisabGoldGrams ?? Decimal.fromInt(85),
        nisabSilverGrams = nisabSilverGrams ?? Decimal.fromInt(595),
        zakatRatePct = zakatRatePct ?? Decimal.parse('2.5');

  final Decimal nisabGoldGrams;
  final Decimal nisabSilverGrams;
  final Decimal zakatRatePct;

  /// [gold24GramPriceEgp]: سعر جرام عيار 24 الخام الحالي.
  /// [goldGramPriceByKarat] و[silverGramPriceByPurity]: أسعار جرام كل باقة.
  ZakatResult compute(
    ZakatInputs inputs, {
    required Decimal gold24GramPriceEgp,
    required Map<int, Decimal> goldGramPriceByKarat,
    required Map<int, Decimal> silverGramPriceByPurity,
  }) {
    // الذهب: يُحوَّل لمكافئ عيار 24 ويقارن بالنصاب.
    var goldPure = zero;
    var goldValue = zero;
    inputs.goldGramsByKarat.forEach((karat, grams) {
      goldPure += grams * AssetConstants.karatFactor(karat);
      goldValue += grams * (goldGramPriceByKarat[karat] ?? zero);
    });
    final goldReached = goldPure >= nisabGoldGrams && goldPure > zero;

    // الفضة: مكافئ الخالص مقابل 595 جرامًا.
    var silverPure = zero;
    var silverValue = zero;
    inputs.silverGramsByPurity.forEach((purity, grams) {
      silverPure += grams * AssetConstants.purityFactor(purity);
      silverValue += grams * (silverGramPriceByPurity[purity] ?? zero);
    });
    final silverReached = silverPure >= nisabSilverGrams && silverPure > zero;

    // النقد: نصابه قيمة نصاب الذهب بسعر السوق.
    final cash = inputs.cashEgp ?? zero;
    final nisabValue = nisabGoldGrams * gold24GramPriceEgp;
    final cashReached = cash >= nisabValue && cash > zero;

    // الذهب والنقد يُضمّان في وعاء واحد نصابه قيمة 85 جرام ذهب خالص بسعر السوق
    // (اختيار المالك في 22 نوفمبر 2026 لمسألة النقد والمجموع). الذهب وحده يبقى
    // بقاعدة 85 جرام خالص بالوزن. إن بلغ الوعاء فالزكاة 2.5٪ على كل ما فيه.
    final poolValue = goldValue + cash;
    final poolHasWealth = poolValue > zero;
    final poolReached = poolHasWealth && (goldReached || poolValue >= nisabValue);

    // الفضة وحدها بقاعدة 595 جرامًا. أما ضمّها مع الذهب والنقد حين لا يبلغ أحدهما
    // نصابه فلا حكم معتمدًا له هنا: يظهر مالًا خارج الحساب فيُعلَّق الرقم للمراجعة.
    var zakatable = zero;
    if (poolReached) zakatable += poolValue;
    if (silverReached) zakatable += silverValue;

    final due = (zakatable * zakatRatePct / hundred).toDecimal(scaleOnInfinitePrecision: 28);

    return ZakatResult(
      gold: ZakatBagResult(
        pureGrams: goldPure,
        nisabGrams: nisabGoldGrams,
        reached: goldReached,
        valueEgp: goldValue,
      ),
      silver: ZakatBagResult(
        pureGrams: silverPure,
        nisabGrams: nisabSilverGrams,
        reached: silverReached,
        valueEgp: silverValue,
      ),
      cashValueEgp: cash,
      cashNisabEgp: nisabValue,
      cashReached: cashReached,
      totalWealthEgp: goldValue + silverValue + cash,
      zakatableEgp: zakatable,
      dueEgp: due,
      reached: poolReached || silverReached,
      nisabValueEgp: nisabValue,
    );
  }
}
