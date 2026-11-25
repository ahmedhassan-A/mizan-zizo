import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_engine.dart';

/// المخزن البعيد الفعلي: دالتان في الخادم بجلسة المستخدم (مفتاح عام فقط؛ RLS وauth.uid() هما الحارس).
/// - `sync_pull()`: لقطة متسقة واحدة لكل جداول المستخدم مع شواهد الحذف.
/// - `sync_push(changes)`: حزمة ذرّية بمقارنة وتبديل على `rev`؛ تعارض واحد يُلغي الحزمة كلها.
/// لا يُرسل owner_id من العميل: الخادم يأخذه من الجلسة.
class SupabaseRemoteStore implements RemoteStore {
  SupabaseRemoteStore(this._client, {String? expectedUid, String? Function()? currentUid, String? Function()? currentToken, this.timeout = const Duration(seconds: 60)})
      // ignore: prefer_initializing_formals
      : _expectedUid = expectedUid,
        _currentUid = currentUid ?? (() => _client.auth.currentSession?.user.id),
        _currentToken = currentToken ?? (() => _client.auth.currentSession?.accessToken);
  final SupabaseClient _client;
  final String? _expectedUid;
  final String? Function() _currentUid;
  final String? Function() _currentToken;

  /// حدّ لكل نداء خادم، حتى لا يبقى نداء معلّقًا عبر تبدّل الحساب.
  final Duration timeout;

  /// نسخة مربوطة بمالك واحد (`u:<uid>`): لا تنادي الخادم إلا إن كانت الجلسة الحالية لهذا المعرّف، وتُسقط النتيجة إن تبدّلت أثناء النداء.
  /// الخادم يأخذ owner من auth.uid() وقت الطلب، فهذا حارس عميل إضافي لا يغيّر الخادم.
  SupabaseRemoteStore boundTo(String ownerId) => SupabaseRemoteStore(_client,
      expectedUid: ownerId.startsWith('u:') ? ownerId.substring(2) : ownerId, currentUid: _currentUid, currentToken: _currentToken, timeout: timeout);

  /// يلتقط {uid, token} في خطوة متزامنة واحدة ويتحقق أن uid هو المالك المتوقع، ثم يُرسل هذا التوكن نفسه صراحةً
  /// (الـSDK يستعمل putIfAbsent لترويسة Authorization، فالترويسة الصريحة تغلب قراءته المتأخرة للجلسة).
  /// فيصل الطلب بهوية A أو يُرفض، ولا يخرج بحمولة A تحت توكن B. غير مربوطة: null فيبقى السلوك القديم.
  String? _captureBearer(String when) {
    final want = _expectedUid;
    if (want == null) return null;
    final uid = _currentUid(), token = _currentToken();
    if (uid != want || token == null || jwtSub(token) != want) throw StateError('session-changed-$when'); // diagnostic only: sync_engine swallows into generic localized failure text
    return token;
  }

  /// `sub` من حمولة JWT (بلا تحقق توقيع: الخادم يتحقق؛ هنا فقط أن التوكن المُرسل يخص المالك المتوقع). غير JWT: null فيُرفض.
  static String? jwtSub(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final m = json.decode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
      return m is Map ? m['sub'] as String? : null;
    } catch (_) {
      return null;
    }
  }

  void _assertSession(String when) {
    final want = _expectedUid;
    if (want == null) return; // غير مربوطة (اختبارات حيّة قديمة)
    if (_currentUid() != want) throw StateError('session-changed-$when'); // diagnostic only: sync_engine swallows into generic localized failure text
  }

  static const _tables = ['bags', 'goals', 'alerts', 'sales', 'zakat_records'];

  @override
  Future<RemoteSnapshot> pull() async {
    final bearer = _captureBearer('before-pull');
    var call = _client.rpc('sync_pull');
    if (bearer != null) call = call.setHeader('Authorization', 'Bearer $bearer');
    final res = await call.timeout(timeout);
    _assertSession('during-pull'); // لقطة جاءت بجلسة حساب آخر تُرمى كلها، لا تُدمج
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
    final bearer = _captureBearer('before-push');
    var call = _client.rpc('sync_push', params: {
      'changes': [for (final o in ops) o.toWire()],
    });
    if (bearer != null) call = call.setHeader('Authorization', 'Bearer $bearer');
    final res = await call.timeout(timeout);
    _assertSession('during-push'); // لا نسجّل revs لمالك إن تبدّلت الجلسة أثناء الدفع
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
