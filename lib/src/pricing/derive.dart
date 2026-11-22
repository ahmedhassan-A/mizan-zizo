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
  })  : buyPremiumPct = buyPremiumPct ?? Decimal.zero,
        scrapDiscountPct = scrapDiscountPct ?? Decimal.zero,
        reservePremiumPct = reservePremiumPct ?? Decimal.zero;

  final Decimal buyPremiumPct;
  final Decimal scrapDiscountPct;
  final Decimal reservePremiumPct;

  static final defaults = PricingConfig();
}

/// محرك الاشتقاق — الفصول 9.3 و9.4 و9.1أ. دوال نقية قابلة للاختبار.
class PriceDeriver {
  const PriceDeriver(this.config);

  final PricingConfig config;

  Decimal _withReserve(Decimal raw) =>
      raw * (one + (config.reservePremiumPct / hundred).toDecimal(scaleOnInfinitePrecision: 28));

  Decimal _buy(Decimal raw) => raw * (one + (config.buyPremiumPct / hundred).toDecimal(scaleOnInfinitePrecision: 28));

  Decimal _sell(Decimal raw) => raw * (one - (config.scrapDiscountPct / hundred).toDecimal(scaleOnInfinitePrecision: 28));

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
            buyEgp: _buy(raw),
            sellEgp: _sell(raw),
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
            buyEgp: _buy(piece),
            sellEgp: _sell(piece),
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

    return PriceBoard(quotes: quotes, capturedAt: spot.capturedAt, stamp: spot.stamp, fxAsOf: spot.fxAsOf);
  }
}
