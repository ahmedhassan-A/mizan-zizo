import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_engine.dart';

/// المخزن البعيد الفعلي عبر PostgREST بجلسة المستخدم (مفتاح عام فقط؛ RLS هو الحارس).
/// كل كتابة تحمل owner_id = المستخدم الحالي، وسياسات الخادم ترفض أي مالك آخر.
/// لم يُختبر على الخادم الحي بعد: اختبار الوحدة يتحقق من شكل الطلبات فقط (انظر docs/SYNC.md).
class SupabaseRemoteStore implements RemoteStore {
  SupabaseRemoteStore(this._client, {String? Function()? userId})
      : _userId = userId ?? (() => _client.auth.currentUser?.id);
  final SupabaseClient _client;
  final String? Function() _userId;

  String get _uid {
    final u = _userId();
    if (u == null) throw StateError('لا جلسة مصادَقة');
    return u;
  }

  @override
  Future<List<Map<String, Object?>>> list(String table) async {
    final rows = await _client.from(table).select().eq('owner_id', _uid);
    return [for (final r in rows) Map<String, Object?>.from(r)];
  }

  @override
  Future<Map<String, Object?>> upsert(String table, Map<String, Object?> row) async {
    final r = await _client
        .from(table)
        .upsert({...row, 'owner_id': _uid}, onConflict: 'owner_id,id')
        .select()
        .single();
    return Map<String, Object?>.from(r);
  }

  @override
  Future<void> insertOnly(String table, Map<String, Object?> row) async {
    await _client.from(table).upsert({...row, 'owner_id': _uid}, onConflict: 'owner_id,id', ignoreDuplicates: true);
  }

  @override
  Future<void> delete(String table, String id) async {
    await _client.from(table).delete().eq('owner_id', _uid).eq('id', id);
  }
}
