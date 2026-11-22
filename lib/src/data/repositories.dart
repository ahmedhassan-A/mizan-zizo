import '../engines/alert_engine.dart';
import 'alerts_db.dart';
import 'portfolio_db.dart';

/// تجهيز المزامنة (قرار المالك 22 نوفمبر 00:53: «لو سجل حساب يقدر يزامنها»).
///
/// الواجهات غير متزامنة (Future) من البداية حتى لا يحتاج إدخال التنفيذ البعيد
/// لاحقًا إلى إعادة هيكلة مواقع الاستدعاء. التنفيذ الوحيد العامل الآن هو المحلي
/// (SQLite). التنفيذ البعيد (سوبا بيز) ينتظر قرار المالك وتهيئة المشروع —
/// لا محاكاة لمزامنة ناجحة، ولا ادعاء عمل لم يُبنَ.

abstract class BagsRepository {
  Future<List<Bag>> loadAll();
  Future<void> upsert(Bag bag);
  Future<bool> remove(String id);
  Future<int> count();
}

class LocalBagsRepository implements BagsRepository {
  const LocalBagsRepository(this._db);
  final PortfolioDb _db;

  @override
  Future<List<Bag>> loadAll() async => _db.loadAll();
  @override
  Future<void> upsert(Bag bag) async => _db.upsert(bag);
  @override
  Future<bool> remove(String id) async => _db.remove(id);
  @override
  Future<int> count() async => _db.count;
}

abstract class AlertRulesRepository {
  Future<List<AlertRule>> loadRules();
  Future<AlertRule?> findDuplicate(AlertRule rule);
  Future<void> upsertRule(AlertRule rule);
  Future<bool> removeRule(String id);
  Future<void> setActive(String id, bool active);
}

class LocalAlertRulesRepository implements AlertRulesRepository {
  const LocalAlertRulesRepository(this._db);
  final AlertsDb _db;

  @override
  Future<List<AlertRule>> loadRules() async => _db.loadRules();
  @override
  Future<AlertRule?> findDuplicate(AlertRule rule) async => _db.findDuplicate(rule);
  @override
  Future<void> upsertRule(AlertRule rule) async => _db.upsertRule(rule);
  @override
  Future<bool> removeRule(String id) async => _db.removeRule(id);
  @override
  Future<void> setActive(String id, bool active) async => _db.setActive(id, active);
}
