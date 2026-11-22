import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../engines/alert_engine.dart';
import 'alerts_db.dart';

final alertsDbProvider = FutureProvider<AlertsDb>((ref) => AlertsDb.open());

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
    db.upsertRule(rule);
    await _refresh();
    return null;
  }

  Future<void> setActive(String id, bool active) async {
    final db = await ref.read(alertsDbProvider.future);
    db.setActive(id, active);
    await _refresh();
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
    db.upsertRule(rule);
    await _refresh();
  }
}

final alertRulesProvider = AsyncNotifierProvider<AlertRulesController, List<AlertRule>>(AlertRulesController.new);

final alertEventsProvider = FutureProvider<List<AlertEvent>>((ref) async {
  final db = await ref.watch(alertsDbProvider.future);
  return db.loadEvents();
});
