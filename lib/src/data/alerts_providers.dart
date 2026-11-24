import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';

import '../engines/alert_engine.dart';
import 'alert_evaluator.dart';
import 'alerts_db.dart';
import 'local_price_history.dart';
import 'auth_state.dart';
import 'pricing_service.dart';

final alertsDbProvider = FutureProvider<AlertsDb>(
    (ref) => AlertsDb.open(ownerId: ref.watch(currentOwnerProvider)));

/// سقف التنبيهات لكل مستخدم. نفس رقم الخادم (trigger alerts_cap، 200): تنبيه 201 محليًا كان سيسمم المزامنة الذرية.
const int kMaxAlertRules = 200;

class AlertLimitReached implements Exception {
  const AlertLimitReached();
  @override
  String toString() => 'alert limit reached ($kMaxAlertRules)';
}

class AlertRulesController extends AsyncNotifier<List<AlertRule>> {
  @override
  Future<List<AlertRule>> build() async {
    final db = await ref.watch(alertsDbProvider.future);
    return db.loadRules();
  }

  Future<void> _refresh() async {
    final db = await ref.read(alertsDbProvider.future);
    state = AsyncData(db.loadRules());
  }

  /// يرجع التنبيه المطابق النشط إن وجد (409 ودية) وإلا يحفظ ويرجع null.
  Future<AlertRule?> createOrDuplicate(AlertRule rule) async {
    final db = await ref.read(alertsDbProvider.future);
    final dup = db.findDuplicate(rule);
    if (dup != null) return dup;
    if (db.loadRules().length >= kMaxAlertRules) throw const AlertLimitReached();
    db.upsertRule(rule);
    await _refresh();
    return null;
  }

  /// يرجع true لو الحفظ نجح. فشل الكتابة المحلية (مساحة/قفل/تلف) لا يُبتلع ولا يترك المفتاح
  /// على قيمة لم تُحفظ: نعيد القراءة من قاعدة البيانات فتعكس الواجهة الحالة الحقيقية.
  Future<bool> setActive(String id, bool active) async {
    final db = await ref.read(alertsDbProvider.future);
    try {
      db.setActive(id, active);
      await _refresh();
      return true;
    } catch (_) {
      try {
        await _refresh();
      } catch (_) {}
      return false;
    }
  }

  /// تعديل الحد فقط. يرجع التنبيه المطابق النشط إن صار التعديل نسخة منه (لا يحفظ)، وإلا null بعد الحفظ.
  Future<AlertRule?> updateLimit(String id, Decimal value) async {
    final db = await ref.read(alertsDbProvider.future);
    final old = db.loadRules().where((r) => r.id == id).firstOrNull;
    if (old == null) return null;
    final next = old.withLimit(value);
    final dup = db.findDuplicate(next);
    if (dup != null) return dup;
    db.upsertRule(next);
    await _refresh();
    return null;
  }

  Future<AlertRule?> remove(String id) async {
    final db = await ref.read(alertsDbProvider.future);
    final old = db.loadRules().where((r) => r.id == id).firstOrNull;
    if (old == null) return null;
    db.removeRule(id);
    await _refresh();
    return old;
  }

  Future<void> restore(AlertRule rule) async {
    final db = await ref.read(alertsDbProvider.future);
    if (db.loadRules().every((r) => r.id != rule.id) && db.loadRules().length >= kMaxAlertRules) throw const AlertLimitReached();
    db.upsertRule(rule);
    await _refresh();
  }
}

final alertRulesProvider = AsyncNotifierProvider<AlertRulesController, List<AlertRule>>(AlertRulesController.new);

final alertEventsProvider = FutureProvider<List<AlertEvent>>((ref) async {
  final db = await ref.watch(alertsDbProvider.future);
  return db.loadEvents();
});

/// سلك التقييم (11.2): عند وصول لوحة أسعار جديدة تُقيَّم القواعد النشطة وتُسجل
/// الأحداث، ثم تُحدَّث قائمة «اتفعلت». يُفعَّل من واجهة التطبيق الرئيسة حتى يظل
/// حيًّا أثناء التشغيل. التجميد عند القِدم والتهدئة داخل المحرك النقي.
final alertEvaluationProvider = Provider<void>((ref) {
  ref.listen(priceBoardProvider, (prev, next) {
    final fetched = next.value;
    if (fetched == null || fetched.quotes.isEmpty) return;
    final board = fetched.withAgeAt(mizanNow());
    Future(() async {
      // فشل التقييم (قاعدة التنبيهات غير متاحة مثلًا) لا يصير خطأ غير ممسوك يوقف الدورة؛
      // نتخطى هذه اللوحة، ويُعاد التقييم مع اللوحة التالية.
      try {
        final db = await ref.read(alertsDbProvider.future);
        var prev = const <String, Decimal>{};
        try {
          prev = ref.read(priceHistoryRecorderProvider)?.previousCloseMap() ?? prev;
        } catch (_) {
          // بلا إغلاق: تنبيهات نسبة التغير لا تُطلق (مرجع مفقود)، والعتبات تعمل كالمعتاد.
        }
        final fired = AlertEvaluator(db).evaluateAll(board, prevCloseRawEgp: prev);
        if (fired.isNotEmpty) ref.invalidate(alertEventsProvider);
      } on Exception {
        return;
      }
    });
  });
});
