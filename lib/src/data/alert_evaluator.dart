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
  List<AlertEvent> evaluateAll(PriceBoard board, {DateTime? now}) {
    final ts = now ?? mizanNow();
    final fired = <AlertEvent>[];
    for (final rule in db.loadRules()) {
      final result = engine.evaluate(rule, board, now: ts);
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
