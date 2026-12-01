import 'package:mizan/src/core/clock.dart';
import 'package:decimal/decimal.dart';

import '../core/assets/catalog.dart';

/// ختم المصدر — الفصل 9.10.
enum SourceStamp {
  /// مشتق من سعر عالمي × سعر الدولار.
  global,

  /// مغذٍّ محلي حقيقي مربوط.
  local,

  /// بذرة تطوير أو مزود وهمي — لا تُعرض كسوق حقيقي أبدًا.
  demo,
}

/// حالة القِدم — الفصل 9.9.
enum StaleLevel {
  /// حتى 15 دقيقة: عرض عادي.
  fresh,

  /// 15 دقيقة إلى 6 ساعات: شارة وبانر، الأرقام معروضة.
  stale,

  /// أكثر من 6 ساعات: تحذير أقوى، إخفاء أسطر الشراء/البيع، إيقاف التنبيهات.
  outdated,
}

StaleLevel staleLevelOf(DateTime capturedAt, DateTime now) {
  final age = now.difference(capturedAt);
  if (age < -kMaxClockSkew) return StaleLevel.outdated;
  if (age <= const Duration(minutes: 15)) return StaleLevel.fresh;
  if (age <= const Duration(hours: 6)) return StaleLevel.stale;
  return StaleLevel.outdated;
}

/// سلة المزود الخام: المعادن بالدولار والدولار بالجنيه وسلة العملات — الفصل 10.1.
class SpotBundle {
  const SpotBundle({
    required this.xauUsd,
    required this.xagUsd,
    required this.usdEgp,
    required this.fxToEgp,
    required this.capturedAt,
    required this.stamp,
    this.fxAsOf,
  });

  final Decimal xauUsd;
  final Decimal xagUsd;
  final Decimal usdEgp;

  /// أسعار العملات مقابل الجنيه (EUR/SAR/GBP/AED/KWD).
  final Map<String, Decimal> fxToEgp;
  final DateTime capturedAt;
  final SourceStamp stamp;

  /// تاريخ أقدم سعر عملة (مرجعي يومي، ليس لحظيًّا). null = غير معروف أو مزود تجريبي.
  final DateTime? fxAsOf;
}

/// لقطة سعر أصل واحد بعد الاشتقاق.
class AssetQuote {
  const AssetQuote({
    required this.asset,
    this.rawEgpPerGram,
    this.rawEgp,
    this.buyEgp,
    this.sellEgp,
    this.changePct,
    this.equivalentGramPrice,
    this.globalUsd,
    required this.isEstimated,
    required this.stale,
    required this.stamp,
    required this.capturedAt,
    this.fxAsOf,
  });

  final AssetDef asset;

  /// سعر الجرام الخام (للجرامات).
  final Decimal? rawEgpPerGram;

  /// سعر القطعة/الوحدة الكاملة (للقطع والعملات).
  final Decimal? rawEgp;

  /// «لو هتشتري» — موسوم تقديري ما دام لا مغذٍّ حقيقي (9.4).
  final Decimal? buyEgp;

  /// «لو هتبيع كسر» — موسوم تقديري.
  final Decimal? sellEgp;

  /// نسبة التغير عن إغلاق اليوم المصري السابق؛ null تُعرض «—» (9.8).
  final Decimal? changePct;

  /// سعر الجرام المعادل للقطع (سطر صغير تحت سعر القطعة).
  final Decimal? equivalentGramPrice;

  /// الرقم الدولاري للأوقية — الوحيدة التي تظهر بالدولار (9.1أ).
  final Decimal? globalUsd;

  final bool isEstimated;
  final StaleLevel stale;
  final SourceStamp stamp;
  final DateTime capturedAt;

  /// تاريخ سعر الصرف المرجعي اليومي المستخدم في قيم الجنيه (مستقل عن وقت سعر المعدن).
  final DateTime? fxAsOf;

  /// أسطر الشراء/البيع تُخفى عند القِدم الشديد (9.9).
  bool get hidesTradeLines => stale == StaleLevel.outdated;

  /// نفس السعر بمستوى قِدم أسوأ (فقط) لو عمر capturedAt الآن تجاوز المشتق. لا يُحسّن القِدم أبدًا.
  AssetQuote withAgeAt(DateTime now) {
    final live = staleLevelOf(capturedAt, now);
    if (live.index <= stale.index) return this;
    return AssetQuote(
      asset: asset,
      rawEgpPerGram: rawEgpPerGram,
      rawEgp: rawEgp,
      buyEgp: buyEgp,
      sellEgp: sellEgp,
      changePct: changePct,
      equivalentGramPrice: equivalentGramPrice,
      globalUsd: globalUsd,
      isEstimated: isEstimated,
      stale: live,
      stamp: stamp,
      capturedAt: capturedAt,
      fxAsOf: fxAsOf,
    );
  }
}

/// لوحة أسعار كاملة لكل الأصول.
class PriceBoard {
  const PriceBoard({
    required this.quotes,
    required this.capturedAt,
    required this.stamp,
    this.fxAsOf,
    this.fxToEgp = const <String, Decimal>{},
  });

  final Map<String, AssetQuote> quotes;

  /// كل أسعار العملات مقابل الجنيه (جنيه لكل وحدة) بما فيها خارج الأصول الخمسة عشر؛ للمحوّل فقط.
  final Map<String, Decimal> fxToEgp;
  final DateTime capturedAt;
  final SourceStamp stamp;
  final DateTime? fxAsOf;

  AssetQuote? operator [](String code) => quotes[code];

  /// لوحة بمستويات القِدم محسوبة على الوقت الحالي (الجهاز)، بلا أي طلب شبكة.
  PriceBoard withAgeAt(DateTime now) => PriceBoard(
        quotes: {for (final e in quotes.entries) e.key: e.value.withAgeAt(now)},
        capturedAt: capturedAt,
        stamp: stamp,
        fxAsOf: fxAsOf,
        fxToEgp: fxToEgp,
      );

  /// التنبيهات تتوقف عند قِدم الأصل (9.9).
  bool isTradeable(String code) {
    final q = quotes[code];
    return q != null && q.stale != StaleLevel.outdated;
  }
}
