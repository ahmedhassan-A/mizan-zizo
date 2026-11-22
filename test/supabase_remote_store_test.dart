import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mizan/src/data/supabase_remote_store.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// يتحقق من شكل الطلبات وتحليل الردود فقط (مسار RPC، الجسم، الترويسات).
/// سلوك الخادم الحي يُختبر في test/live_sync_test.dart (يُشغَّل يدويًّا بمتغيرات بيئة).
void main() {
  late List<http.Request> seen;
  late SupabaseRemoteStore store;
  late String responseBody;

  setUp(() {
    seen = [];
    responseBody = '{}';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'publishable-key-for-test',
      httpClient: MockClient((req) async {
        seen.add(req);
        return http.Response(responseBody, 200, request: req, headers: {'content-type': 'application/json'});
      }),
    );
    store = SupabaseRemoteStore(client);
  });

  test('pull ينادي sync_pull ويحلل الصفوف وrev وشواهد الحذف', () async {
    responseBody = jsonEncode({
      'bags': [
        {'id': 'b1', 'rev': 12, 'weight_grams': '10.000000'}
      ],
      'goals': [],
      'alerts': [],
      'sales': [],
      'zakat_records': [],
      'tombstones': [
        {'tbl': 'goals', 'id': 'g1', 'rev': 15}
      ],
      'complete': true,
    });
    final s = await store.pull();
    expect(seen.single.url.path, '/rest/v1/rpc/sync_pull');
    expect(s.complete, isTrue);
    expect(s.rows['bags']!['b1']!.rev, 12);
    expect(s.tombstones['goals']!['g1'], 15);
  });

  test('pull يرفض لقطة بلا جدول أو غير مكتملة', () async {
    responseBody = jsonEncode({'bags': [], 'complete': true});
    await expectLater(store.pull(), throwsA(isA<StateError>()));
    responseBody = jsonEncode({
      'bags': [], 'goals': [], 'alerts': [], 'sales': [], 'zakat_records': [], 'tombstones': [], 'complete': false,
    });
    expect((await store.pull()).complete, isFalse);
  });

  test('push يرسل الحزمة كلها في طلب واحد بلا owner_id من العميل', () async {
    responseBody = jsonEncode({
      'ok': true,
      'revs': [
        {'tbl': 'bags', 'id': 'b1', 'rev': 21}
      ],
    });
    final res = await store.push([
      PushOp('bags', PushOpKind.update, 'b1', baseRev: 12, row: {'weight_grams': '4'}),
      PushOp('sales', PushOpKind.insert, 's1', row: {'sold_grams': '6'}),
      PushOp('goals', PushOpKind.delete, 'g1', baseRev: 3),
    ]);
    expect(seen.length, 1);
    expect(seen.single.url.path, '/rest/v1/rpc/sync_push');
    final body = jsonDecode(seen.single.body) as Map;
    final ch = body['changes'] as List;
    expect(ch.map((c) => c['op']), ['update', 'insert', 'delete']);
    expect(ch[0]['base_rev'], 12);
    expect(ch[1].containsKey('base_rev'), isFalse);
    expect(body.toString().contains('owner_id'), isFalse);
    expect(res.ok, isTrue);
    expect(res.revs['bags/b1'], 21);
  });

  test('push يعيد التعارض كما هو ولا يعدّه نجاحًا', () async {
    responseBody = jsonEncode({
      'ok': false,
      'conflicts': [
        {'tbl': 'bags', 'id': 'b1', 'reason': 'changed'}
      ],
    });
    final res = await store.push([PushOp('bags', PushOpKind.update, 'b1', baseRev: 1, row: {})]);
    expect(res.ok, isFalse);
    expect(res.conflicts, ['bags/b1']);
  });

  test('حزمة فارغة لا ترسل شيئًا', () async {
    expect((await store.push([])).ok, isTrue);
    expect(seen, isEmpty);
  });
}
