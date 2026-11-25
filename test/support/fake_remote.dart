import 'package:decimal/decimal.dart';
import 'package:mizan/src/data/sync_engine.dart';

/// خادم وهمي يحاكي دلالات sync_pull/sync_push: rev عالمي يتزايد، شواهد حذف دائمة،
/// حزمة ذرّية بمقارنة وتبديل، ومبيعات/زكاة لا تُعدَّل. أعداد numeric(18,6) نصوصًا بأصفار.
class FakeRemote implements RemoteStore {
  static const names = ['bags', 'goals', 'alerts', 'sales', 'zakat_records'];
  final Map<String, Map<String, Map<String, Object?>>> data = {
    for (final t in names) t: {},
  };
  final Map<String, Map<String, int>> tombs = {for (final t in names) t: {}};
  int _rev = 100;
  bool failPull = false;
  bool failPush = false;

  /// يثبّت الحزمة ثم يرمي (يحاكي ضياع الرد بعد النجاح).
  bool dropResponseAfterCommit = false;

  /// لقطة ناقصة (يحاكي جلبًا مبتورًا أو خطأ صلاحيات): بعض الصفوف غائبة.
  Set<String> hideIds = {};
  bool snapshotIncomplete = false;
  int pushes = 0;

  /// كل حزمة دُفعت (للتحقق من التجزئة وبقاء الوحدة الذرّية معًا).
  final List<List<PushOp>> pushLog = [];

  /// يرمي هذا الخطأ عند الحزمة رقم N (يبدأ من 1) قبل تطبيقها.
  int? throwOnPush;
  String throwMessage = 'boom';

  /// يرمي رفض حجم من الخادم لأي حزمة تحوي عملية يطابقها هذا الشرط (يحاكي sync_cap_ لوحدة واحدة).
  bool Function(PushOp)? rejectSizeIf;

  static const _money = {
    'weight_grams',
    'paid_egp_per_gram',
    'making_paid_egp',
    'target_grams',
    'threshold_egp',
    'change_pct',
    'sold_grams',
    'gross_egp',
    'fees_egp',
    'cost_basis_egp',
    'realized_profit_egp',
  };

  int nextRev() => ++_rev;

  Map<String, Object?> _stored(Map<String, Object?> row, int rev) {
    final m = Map<String, Object?>.of(row);
    for (final k in _money) {
      final v = m[k];
      if (v is String) m[k] = Decimal.parse(v).toStringAsFixed(6);
    }
    m['rev'] = rev;
    m['updated_at'] = '2026-11-22T12:00:00.000000+00:00';
    m['created_at'] ??= '2026-11-22T12:00:00.000000+00:00';
    return m;
  }

  /// تعديل «من جهاز آخر» مباشرة في الخادم.
  void serverEdit(String table, String id, Map<String, Object?> changes) {
    data[table]![id] = _stored({...data[table]![id]!, ...changes}, nextRev());
  }

  void serverDelete(String table, String id) {
    data[table]!.remove(id);
    tombs[table]![id] = nextRev();
  }

  @override
  Future<RemoteSnapshot> pull() async {
    if (failPull) throw Exception('offline');
    return RemoteSnapshot(
      complete: !snapshotIncomplete,
      rows: {
        for (final t in names)
          t: {
            for (final e in data[t]!.entries)
              if (!hideIds.contains(e.key))
                e.key: RemoteRow(e.value['rev']! as int, Map.of(e.value)),
          },
      },
      tombstones: {for (final t in names) t: Map.of(tombs[t]!)},
    );
  }

  @override
  Future<PushResult> push(List<PushOp> ops) async {
    if (failPush) throw Exception('offline');
    pushes++;
    pushLog.add(List.of(ops));
    if (throwOnPush == pushes) throw Exception(throwMessage);
    if (rejectSizeIf != null && ops.any(rejectSizeIf!))
      throw Exception('sync_cap_change: single change too large');
    // نطبّق على نسخة ثم نثبّت كلها أو لا شيء.
    final d = {
      for (final t in names) t: Map<String, Map<String, Object?>>.of(data[t]!),
    };
    final tb = {for (final t in names) t: Map<String, int>.of(tombs[t]!)};
    final conflicts = <String>[];
    final revs = <String, int>{};
    for (final o in ops) {
      final t = d[o.table]!;
      switch (o.kind) {
        case PushOpKind.insert:
          if (t.containsKey(o.id)) {
            conflicts.add('${o.table}/${o.id}');
          } else {
            final rev = nextRev();
            t[o.id] = _stored(o.row!, rev);
            tb[o.table]!.remove(o.id);
            revs['${o.table}/${o.id}'] = rev;
          }
        case PushOpKind.update:
          if (o.table == 'sales' || o.table == 'zakat_records')
            throw Exception('insert-only');
          if (t[o.id]?['rev'] != o.baseRev) {
            conflicts.add('${o.table}/${o.id}');
          } else {
            final rev = nextRev();
            t[o.id] = _stored({...t[o.id]!, ...o.row!}, rev);
            revs['${o.table}/${o.id}'] = rev;
          }
        case PushOpKind.delete:
          final ex = t[o.id];
          if (ex != null) {
            if (ex['rev'] != o.baseRev) {
              conflicts.add('${o.table}/${o.id}');
            } else {
              t.remove(o.id);
              tb[o.table]![o.id] = nextRev();
            }
          }
      }
    }
    if (conflicts.isNotEmpty) return PushResult.conflict(conflicts);
    for (final n in names) {
      data[n]!
        ..clear()
        ..addAll(d[n]!);
      tombs[n]!
        ..clear()
        ..addAll(tb[n]!);
    }
    if (dropResponseAfterCommit) throw Exception('response lost');
    return PushResult.ok(revs);
  }
}
