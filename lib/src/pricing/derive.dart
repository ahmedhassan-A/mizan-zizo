import 'package:mizan/src/core/clock.dart';
import 'package:decimal/decimal.dart';

import '../core/assets/catalog.dart';
import '../core/money/money.dart';
import 'models.dart';

/// إعدادات التسعير من AppConfig (9.12).
class PricingConfig {
  PricingConfig({
    Decimal? buyPremiumPct,
    Decimal? scrapDiscountPct,
    Decimal? reservePremiumPct,
    Decimal? fxPremiumPct,
    Decimal? goldSpreadEgpPerGram,
    Decimal? poundFactor,
    Decimal? poundSpreadEgp,
  })  : fxPremiumPct = fxPremiumPct ?? Decimal.zero,
        goldSpreadEgpPerGram = goldSpreadEgpPerGram ?? Decimal.zero,
        poundFactor = poundFactor ?? Decimal.one,
        poundSpreadEgp = poundSpreadEgp ?? Decimal.zero,
        buyPremiumPct = buyPremiumPct ?? Decimal.zero,
        scrapDiscountPct = scrapDiscountPct ?? Decimal.zero,
        reservePremiumPct = reservePremiumPct ?? Decimal.zero;

  final Decimal buyPremiumPct;
  final Decimal scrapDiscountPct;
  final Decimal reservePremiumPct;

  /// فرق سعر الدولار بالجنيه في السوق المحلي عن سعر البنك (Frankfurter)، بالنسبة المئوية.
  /// يُطبَّق على سعر الشراء فقط، فتبقى القيمة الخام وسجل التغير اليومي على أساس واحد.
  /// الافتراضي 3.8 من مطابقة 1 ديسمبر 2026 بموقع المرجع (GCT، لقطة 19:16 القاهرة):
  /// عيار 24 شراء 6551.81. المعادل الفعلي لسعر الدولار في الذهب ≈ 56.43 (أعلى ~4.6%
  /// من سعر الدولار المعروض عندهم 53.94)، والعلاوة فوق Frankfurter (54.425) تمتص
  /// فرق لقطة الأونصة بين gold-api والموقع. تقدير متحرك؛ يُضبط عن بُعد من app_config. التفاصيل في الملف أدناه.
  final Decimal fxPremiumPct;

  /// فرق ثابت بالجنيه للجرام بين الشراء والبيع في الذهب (البيع = الشراء − الفرق).
  final Decimal goldSpreadEgpPerGram;

  /// الجنيه الذهب = 8 جرام عيار 21 (شراء) × المعامل (أقل قليلًا من 8 × عيار 21).
  final Decimal poundFactor;

  /// فرق ثابت بالجنيه بين شراء وبيع الجنيه الذهب.
  final Decimal poundSpreadEgp;

  /// محايد: بلا علاوة ولا فرق (سلوك الخادم والاختبارات المرجعية، تطابق الخادم).
  static final defaults = PricingConfig();

  /// القيم المدمجة في التطبيق لتقريب سعر تاجر محلي (تقدير، وليس سعر تاجر حي):
  /// علاوة دولار 3.8%، فرق ثابت 20 جنيه للجرام (مطابق لفرق الموقع المرجعي بالضبط)،
  /// جنيه ذهب = 8 × عيار 21 × 1.002 (الموقع يضيف ~94 جنيه سك على شراء الجنيه: 45956.64
  /// مقابل 45862.72)، وفرق جنيه 253.92 (= 8 × 20 + 94 تقريبًا: بيع الجنيه = 8 × بيع عيار 21 بالضبط).
  /// مصدرها لقطة GCT في 1 ديسمبر 2026 19:16 القاهرة (أُرسلت كمرجع مالك). تتغير عن بُعد
  /// من app_config دون تحديث التطبيق. اختبار المطابقة: test/price_market_fit_test.dart.
  static final dealerEstimate = PricingConfig(
    fxPremiumPct: Decimal.parse('3.8'),
    goldSpreadEgpPerGram: Decimal.fromInt(20),
    poundFactor: Decimal.parse('1.002'),
    poundSpreadEgp: Decimal.parse('253.92'),
  );
}

/// محرك الاشتقاق — الفصول 9.3 و9.4 و9.1أ. دوال نقية قابلة للاختبار.
class PriceDeriver {
  const PriceDeriver(this.config);

  final PricingConfig config;

  Decimal _withReserve(Decimal raw) =>
      raw * (one + (config.reservePremiumPct / hundred).toDecimal(scaleOnInfinitePrecision: 28));

  Decimal _buy(Decimal raw) => raw * (one + (config.buyPremiumPct / hundred).toDecimal(scaleOnInfinitePrecision: 28));

  Decimal _sell(Decimal raw) => raw * (one - (config.scrapDiscountPct / hundred).toDecimal(scaleOnInfinitePrecision: 28));

  Decimal get _fx => one + (config.fxPremiumPct / hundred).toDecimal(scaleOnInfinitePrecision: 28);

  /// شراء الذهب بالجرام: الخام × علاوة الدولار المحلي × علاوة الشراء (إن وُجدت).
  Decimal _goldBuy(Decimal raw) => _buy(raw) * _fx;

  /// بيع الذهب = (الخام بعد خصم الكسر) × علاوة الدولار − فرق ثابت (لا يقل عن صفر).
  /// بلا خصم كسر ولا علاوة شراء يساوي الشراء − الفرق تمامًا؛ وبلا علاوة ولا فرق يطابق السلوك القديم.
  Decimal _goldSell(Decimal raw, Decimal factor, Decimal spread) {
    final v = _sell(raw) * _fx * factor - spread;
    return v < zero ? zero : v;
  }

  /// جرام عيار K الخام بالجنيه: XAU_USD ÷ الأوقية × USD_EGP × (K÷24) ثم علاوة السلامة.
  Decimal goldGramRaw(Decimal xauUsd, Decimal usdEgp, int karat) {
    final base = (xauUsd / AssetConstants.troyOunceGrams).toDecimal(scaleOnInfinitePrecision: 28) * usdEgp;
    return _withReserve(base * AssetConstants.karatFactor(karat));
  }

  /// جرام فضة بنقاء F الخام بالجنيه.
  Decimal silverGramRaw(Decimal xagUsd, Decimal usdEgp, int purity) {
    final base = (xagUsd / AssetConstants.troyOunceGrams).toDecimal(scaleOnInfinitePrecision: 28) * usdEgp;
    return _withReserve(base * AssetConstants.purityFactor(purity));
  }

  /// يبني اللوحة كاملة من السلة الخام.
  /// [prevCloseEgp]: إغلاق اليوم المصري السابق لكل أصل؛ غيابه = تغير «—» (9.8).
  PriceBoard derive(
    SpotBundle spot, {
    Map<String, Decimal> prevCloseEgp = const {},
    DateTime? now,
  }) {
    final ts = now ?? mizanNow();
    final quotes = <String, AssetQuote>{};

    Decimal? changePctOf(String code, Decimal? current) {
      final prev = prevCloseEgp[code];
      if (prev == null || prev == zero || current == null) return null;
      // (الحالي − الإغلاق السابق) ÷ الإغلاق السابق × 100 — ممنوع «0.00%» مفبركة (9.8).
      return (((current - prev) / prev).toDecimal(scaleOnInfinitePrecision: 28) * hundred);
    }

    for (final asset in kAssets) {
      AssetQuote? q;
      switch (asset.kind) {
        case AssetKind.goldGram:
          final raw = goldGramRaw(spot.xauUsd, spot.usdEgp, asset.karat!);
          q = AssetQuote(
            asset: asset,
            rawEgpPerGram: raw,
            buyEgp: _goldBuy(raw),
            sellEgp: _goldSell(raw, one, config.goldSpreadEgpPerGram),
            changePct: changePctOf(asset.code, raw),
            isEstimated: true,
            stale: staleLevelOf(spot.capturedAt, ts),
            stamp: spot.stamp,
            capturedAt: spot.capturedAt,
            fxAsOf: spot.fxAsOf,
          );
        case AssetKind.silverGram:
          final raw = silverGramRaw(spot.xagUsd, spot.usdEgp, asset.purity!);
          q = AssetQuote(
            asset: asset,
            rawEgpPerGram: raw,
            buyEgp: _buy(raw),
            sellEgp: _sell(raw),
            changePct: changePctOf(asset.code, raw),
            isEstimated: true,
            stale: staleLevelOf(spot.capturedAt, ts),
            stamp: spot.stamp,
            capturedAt: spot.capturedAt,
            fxAsOf: spot.fxAsOf,
          );
        case AssetKind.goldPiece:
          final gramRaw = goldGramRaw(spot.xauUsd, spot.usdEgp, asset.pieceKarat!);
          final grams = AssetConstants.pieceGramsOf(asset.code);
          final piece = gramRaw * grams;
          q = AssetQuote(
            asset: asset,
            rawEgp: piece,
            buyEgp: asset.code == 'GOLD_POUND' ? _buy(piece) * _fx * config.poundFactor : _buy(piece),
            sellEgp: asset.code == 'GOLD_POUND'
                ? _goldSell(piece, config.poundFactor, config.poundSpreadEgp)
                : _sell(piece),
            changePct: changePctOf(asset.code, piece),
            equivalentGramPrice: gramRaw,
            globalUsd: asset.code == 'GOLD_OUNCE' ? spot.xauUsd : null,
            isEstimated: true,
            stale: staleLevelOf(spot.capturedAt, ts),
            stamp: spot.stamp,
            capturedAt: spot.capturedAt,
            fxAsOf: spot.fxAsOf,
          );
        case AssetKind.currency:
          final rate = asset.code == 'USD' ? spot.usdEgp : spot.fxToEgp[asset.code];
          q = AssetQuote(
            asset: asset,
            rawEgp: rate,
            changePct: changePctOf(asset.code, rate),
            isEstimated: false,
            stale: staleLevelOf(spot.capturedAt, ts),
            stamp: spot.stamp,
            capturedAt: spot.capturedAt,
            fxAsOf: spot.fxAsOf,
          );
      }
      quotes[asset.code] = q;
    }

    return PriceBoard(quotes: quotes, capturedAt: spot.capturedAt, stamp: spot.stamp, fxAsOf: spot.fxAsOf, fxToEgp: spot.fxToEgp);
  }
}
