import 'package:decimal/decimal.dart';
import 'package:mizan/src/core/clock.dart';
import 'alerts_db.dart';
import '../engines/alert_engine.dart';
import '../pricing/models.dart';

/// سلك التقييم (11.2): عند وصول لوحة أسعار جديدة يقيّم القواعد النشطة ويسجل الأحداث.
/// التجميد عند القِدم والتهدئة داخل المحرك النقي؛ هنا الآثار الجانبية فقط.
class AlertEvaluator {
  const AlertEvaluator(this.db, {this.engine = const AlertEngine()});

  final AlertsDb db;
  final AlertEngine engine;

  /// يقيّم كل القواعد النشطة على اللوحة ويرجع الأحداث المسجلة.
  /// لا يقيّم شيئًا لو اللوحة كلها قديمة (outdated) — فخ السعر القديم (7.5).
  ///
  /// [prevCloseRawEgp]: إغلاق أمس الخام لكل أصل (من السجل المحلي). تُقاس نسبة التغير
  /// على الأساس نفسه الذي اختارته القاعدة بتحجيم الإغلاق بنسبة الأساس إلى الخام، فلا يختلط
  /// الأساس بعلاوة الشراء/البيع. غياب الإغلاق = لا إطلاق.
  List<AlertEvent> evaluateAll(PriceBoard board, {DateTime? now, Map<String, Decimal> prevCloseRawEgp = const {}}) {
    final ts = now ?? mizanNow();
    final fired = <AlertEvent>[];
    for (final rule in db.loadRules()) {
      Decimal? prev = prevCloseRawEgp[rule.assetCode];
      final q = board[rule.assetCode];
      if (prev != null && q != null && rule.basis != AlertBasis.raw) {
        final raw = q.rawEgpPerGram ?? q.rawEgp;
        final basis = rule.basis == AlertBasis.buy ? q.buyEgp : q.sellEgp;
        prev = (raw == null || raw == Decimal.zero || basis == null)
            ? null
            : prev * (basis / raw).toDecimal(scaleOnInfinitePrecision: 28);
      }
      final result = engine.evaluate(rule, board, prevCloseEgp: prev, now: ts);
      if (!result.fired) continue;
      final event = AlertEvent(
        id: 'evt-${ts.microsecondsSinceEpoch}-${rule.id}',
        alertId: rule.id,
        priceEgp: result.priceEgp!,
        firedAt: ts,
      );
      db.recordEvent(event);
      fired.add(event);
    }
    return fired;
  }
}
