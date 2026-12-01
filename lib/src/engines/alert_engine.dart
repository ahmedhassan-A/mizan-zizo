import 'package:mizan/src/core/clock.dart';
import 'package:decimal/decimal.dart';

import '../core/money/money.dart';
import '../pricing/models.dart';

enum AlertDirection { above, below }

/// أساس التقييم (11.2): خام / شراء / بيع.
enum AlertBasis { raw, buy, sell }

enum AlertKind { threshold, changePct }

class AlertRule {
  const AlertRule({
    required this.id,
    required this.assetCode,
    required this.kind,
    this.direction,
    this.thresholdEgp,
    this.changePct,
    this.basis = AlertBasis.raw,
    this.cooldownMin = 60,
    this.lastTriggeredAt,
    this.active = true,
    this.createdAt,
  });

  final String id;
  final String assetCode;
  final AlertKind kind;

  /// للنوع THRESHOLD.
  final AlertDirection? direction;
  final Decimal? thresholdEgp;

  /// للنوع CHANGE_PCT (19.2): نسبة موجبة بسقف 50.
  final Decimal? changePct;

  final AlertBasis basis;
  final int cooldownMin;
  final DateTime? lastTriggeredAt;
  final bool active;

  /// وقت إنشاء التنبيه (من قاعدة البيانات)؛ null لقاعدة لم تُحفظ بعد.
  final DateTime? createdAt;

  /// نسخة بحد جديد فقط؛ يبقى الباقي كما هو (7.5 تعديل الحد).
  AlertRule withLimit(Decimal value) => AlertRule(
    id: id,
    assetCode: assetCode,
    kind: kind,
    direction: direction,
    thresholdEgp: kind == AlertKind.threshold ? value : thresholdEgp,
    changePct: kind == AlertKind.changePct ? value : changePct,
    basis: basis,
    cooldownMin: cooldownMin,
    lastTriggeredAt: lastTriggeredAt,
    active: active,
    createdAt: createdAt,
  );
}

class AlertEvaluation {
  const AlertEvaluation({
    required this.rule,
    required this.fired,
    this.reason,
    this.priceEgp,
  });

  final AlertRule rule;
  final bool fired;

  /// سبب صادق عند عدم الإطلاق: «تهدئة»، «أسعار قديمة»، «مرجع مفقود».
  final String? reason;
  final Decimal? priceEgp;
}

/// محرك التنبيهات — الفصلان 11.2 و19.2.
/// التقييم دالة نقية تأخذ لوحة الأسعار وتقرر؛ الآثار الجانبية عند المستدعي.
class AlertEngine {
  const AlertEngine();

  static final maxChangePct = Decimal.fromInt(50);

  Decimal? _basisPrice(AlertRule rule, AssetQuote q) {
    switch (rule.basis) {
      case AlertBasis.raw:
        return q.rawEgpPerGram ?? q.rawEgp;
      case AlertBasis.buy:
        return q.buyEgp;
      case AlertBasis.sell:
        return q.sellEgp;
    }
  }

  AlertEvaluation evaluate(
    AlertRule rule,
    PriceBoard board, {
    Decimal? prevCloseEgp,
    DateTime? now,
  }) {
    final ts = now ?? mizanNow();
    if (!rule.active)
      return AlertEvaluation(rule: rule, fired: false, reason: 'inactive');

    final quote = board[rule.assetCode];
    if (quote == null)
      return AlertEvaluation(rule: rule, fired: false, reason: 'unknown-asset');

    // يتوقف عند القِدم: لا إشعار مبني على رقم مضلل (9.9).
    if (quote.stale == StaleLevel.outdated) {
      return AlertEvaluation(rule: rule, fired: false, reason: 'outdated');
    }

    // التهدئة: لا إطلاق قبل انقضاء المدة منذ lastTriggeredAt.
    final last = rule.lastTriggeredAt;
    if (last != null && ts.difference(last).inMinutes < rule.cooldownMin) {
      return AlertEvaluation(rule: rule, fired: false, reason: 'cooldown');
    }

    switch (rule.kind) {
      case AlertKind.threshold:
        // A row pulled from the server can be incomplete (the DB allows kind=threshold with no limit):
        // skip it instead of throwing and stopping every other alert.
        final limit = rule.thresholdEgp;
        if (limit == null || rule.direction == null) {
          return AlertEvaluation(rule: rule, fired: false, reason: 'bad-rule');
        }
        final price = _basisPrice(rule, quote);
        if (price == null) {
          return AlertEvaluation(
            rule: rule,
            fired: false,
            reason: 'basis-unavailable',
          );
        }
        final fired = rule.direction == AlertDirection.above
            ? price >= limit
            : price <= limit;
        return AlertEvaluation(rule: rule, fired: fired, priceEgp: price);

      case AlertKind.changePct:
        // مرجع المقارنة: إغلاق أمس بتوقيت القاهرة؛ غيابه = لا إطلاق (مثال 14).
        if (prevCloseEgp == null || prevCloseEgp == zero) {
          return AlertEvaluation(
            rule: rule,
            fired: false,
            reason: 'reference-missing',
          );
        }
        final limitPct = rule.changePct;
        if (limitPct == null)
          return AlertEvaluation(rule: rule, fired: false, reason: 'bad-rule');
        final price = _basisPrice(rule, quote);
        if (price == null) {
          return AlertEvaluation(
            rule: rule,
            fired: false,
            reason: 'basis-unavailable',
          );
        }
        final change =
            (((price - prevCloseEgp) / prevCloseEgp).toDecimal(
                      scaleOnInfinitePrecision: 28,
                    ) *
                    hundred)
                .abs();
        return AlertEvaluation(
          rule: rule,
          fired: change >= limitPct,
          priceEgp: price,
        );
    }
  }
}
