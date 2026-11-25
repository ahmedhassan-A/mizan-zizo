import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_engine.dart';

/// المخزن البعيد الفعلي: دالتان في الخادم بجلسة المستخدم (مفتاح عام فقط؛ RLS وauth.uid() هما الحارس).
/// - `sync_pull()`: لقطة متسقة واحدة لكل جداول المستخدم مع شواهد الحذف.
/// - `sync_push(changes)`: حزمة ذرّية بمقارنة وتبديل على `rev`؛ تعارض واحد يُلغي الحزمة كلها.
/// لا يُرسل owner_id من العميل: الخادم يأخذه من الجلسة.
class SupabaseRemoteStore implements RemoteStore {
  SupabaseRemoteStore(this._client);
  final SupabaseClient _client;

  static const _tables = ['bags', 'goals', 'alerts', 'sales', 'zakat_records'];

  @override
  Future<RemoteSnapshot> pull() async {
    final res = await _client.rpc('sync_pull');
    if (res is! Map) throw StateError('unexpected-sync_pull-response'); // diagnostic only: sync_engine swallows into generic localized failure text
    final rows = <String, Map<String, RemoteRow>>{};
    for (final t in _tables) {
      final list = res[t];
      if (list is! List) throw StateError('snapshot-missing-table: $t'); // diagnostic only: sync_engine swallows into generic localized failure text
      rows[t] = {
        for (final e in list)
          (e as Map)['id'] as String: RemoteRow((e['rev'] as num).toInt(), Map<String, Object?>.from(e)),
      };
    }
    final tombs = <String, Map<String, int>>{for (final t in _tables) t: {}};
    final tl = res['tombstones'];
    if (tl is! List) throw StateError('snapshot-missing-tombstones'); // diagnostic only: sync_engine swallows into generic localized failure text
    for (final e in tl) {
      final m = e as Map;
      tombs[m['tbl'] as String]?[m['id'] as String] = (m['rev'] as num).toInt();
    }
    return RemoteSnapshot(rows: rows, tombstones: tombs, complete: res['complete'] == true);
  }

  @override
  Future<PushResult> push(List<PushOp> ops) async {
    if (ops.isEmpty) return PushResult.ok(const {});
    final res = await _client.rpc('sync_push', params: {
      'changes': [for (final o in ops) o.toWire()],
    });
    if (res is! Map) throw StateError('unexpected-sync_push-response'); // diagnostic only: sync_engine swallows into generic localized failure text
    if (res['ok'] == true) {
      return PushResult.ok({
        for (final r in (res['revs'] as List? ?? const []))
          '${(r as Map)['tbl']}/${r['id']}': (r['rev'] as num).toInt(),
      });
    }
    final cs = [for (final c in (res['conflicts'] as List? ?? const [])) '${(c as Map)['tbl']}/${c['id']}'];
    return PushResult.conflict(cs.isEmpty ? ['unknown'] : cs);
  }
}
