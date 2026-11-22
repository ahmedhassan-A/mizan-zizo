import 'package:decimal/decimal.dart';
import 'package:mizan/src/data/sync_engine.dart';

/// خادم وهمي يحاكي سوبا بيز: أعداد numeric(18,6) بأصفار، أزمنة +00:00، مشغّل تحديث
/// يضع updated_at بساعة الخادم، سجلات الزكاة والمبيعات بلا تحديث.
class FakeRemote implements RemoteStore {
  final Map<String, Map<String, Map<String, Object?>>> data = {
    for (final t in ['bags', 'goals', 'alerts', 'sales', 'zakat_records']) t: {},
  };
  DateTime clock = DateTime.utc(2026, 11, 22, 12);
  bool failList = false;
  bool failWrites = false;
  int upserts = 0;
  int deletes = 0;

  DateTime tick() => clock = clock.add(const Duration(minutes: 1));

  static String _t(DateTime d) => '${d.toIso8601String().replaceFirst('Z', '')}+00:00';

  @override
  Future<List<Map<String, Object?>>> list(String table) async {
    if (failList) throw Exception('offline');
    return data[table]!.values.map((e) => Map<String, Object?>.of(e)).toList();
  }

  @override
  Future<Map<String, Object?>> upsert(String table, Map<String, Object?> row) async {
    if (failWrites) throw Exception('offline');
    upserts++;
    final id = row['id'] as String;
    final stored = Map<String, Object?>.of(row);
    for (final e in row.entries) {
      if (e.value is String && RegExp(r'^\d+(\.\d+)?$').hasMatch(e.value as String) && e.key != 'id') {
        if (const {'weight_grams', 'paid_egp_per_gram', 'making_paid_egp', 'target_grams', 'threshold_egp', 'change_pct'}
            .contains(e.key)) {
          stored[e.key] = Decimal.parse(e.value as String).toStringAsFixed(6);
        }
      }
    }
    stored['updated_at'] = _t(tick()); // مشغّل الخادم يضع الوقت عند كل كتابة
    if (!data[table]!.containsKey(id)) stored['updated_at'] = _t(tick());
    data[table]![id] = stored;
    return Map.of(stored);
  }

  @override
  Future<void> insertOnly(String table, Map<String, Object?> row) async {
    if (failWrites) throw Exception('offline');
    data[table]!.putIfAbsent(row['id'] as String, () => Map.of(row));
  }

  @override
  Future<void> delete(String table, String id) async {
    if (failWrites) throw Exception('offline');
    deletes++;
    data[table]!.remove(id);
  }
}

