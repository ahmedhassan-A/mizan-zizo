import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mizan/src/data/supabase_remote_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// يتحقق من شكل الطلبات إلى PostgREST فقط (المسار، المعاملات، الترويسات، الجسم).
/// لا يثبت سلوك الخادم الحي ولا سياسات RLS: تلك تُختبر بالفحوص في supabase/tests.
void main() {
  const uid = '11111111-1111-1111-1111-111111111111';
  late List<http.Request> seen;
  late SupabaseRemoteStore store;
  late String responseBody;

  setUp(() {
    seen = [];
    responseBody = '[]';
    final client = SupabaseClient(
      'https://example.supabase.co',
      'publishable-key-for-test',
      httpClient: MockClient((req) async {
        seen.add(req);
        return http.Response(responseBody, 200, request: req, headers: {'content-type': 'application/json'});
      }),
    );
    store = SupabaseRemoteStore(client, userId: () => uid);
  });

  test('list: يقيّد بالمالك الحالي', () async {
    responseBody = '[{"id":"b1","owner_id":"$uid"}]';
    final rows = await store.list('bags');
    expect(rows.single['id'], 'b1');
    expect(seen.single.method, 'GET');
    expect(seen.single.url.path, '/rest/v1/bags');
    expect(seen.single.url.queryParameters['owner_id'], 'eq.$uid');
  });

  test('upsert: on_conflict بالمالك والمعرف، المالك في الجسم، يطلب الصف المخزن', () async {
    responseBody = '{"id":"b1","updated_at":"2026-11-22T12:00:00+00:00"}';
    final stored = await store.upsert('bags', {'id': 'b1', 'weight_grams': '10.5'});
    expect(stored['updated_at'], '2026-11-22T12:00:00+00:00');
    final r = seen.single;
    expect(r.method, 'POST');
    expect(r.url.queryParameters['on_conflict'], 'owner_id,id');
    expect(r.headers['Prefer'], contains('resolution=merge-duplicates'));
    expect(r.headers['Prefer'], contains('return=representation'));
    final body = jsonDecode(r.body) as Map;
    expect(body['owner_id'], uid);
    expect(body['weight_grams'], '10.5');
  });

  test('insertOnly: يتجاهل المكرر ولا يعدّل', () async {
    await store.insertOnly('zakat_records', {'id': 'zr_1', 'report_json': {'v': 1}});
    final r = seen.single;
    expect(r.headers['Prefer'], contains('resolution=ignore-duplicates'));
    expect(r.url.queryParameters['on_conflict'], 'owner_id,id');
    expect((jsonDecode(r.body) as Map)['owner_id'], uid);
  });

  test('delete: بالمالك والمعرف معًا', () async {
    await store.delete('bags', 'b1');
    final r = seen.single;
    expect(r.method, 'DELETE');
    expect(r.url.queryParameters['owner_id'], 'eq.$uid');
    expect(r.url.queryParameters['id'], 'eq.b1');
  });

  test('بلا جلسة: يرفض قبل أي طلب', () async {
    final client = SupabaseClient('https://example.supabase.co', 'k', httpClient: MockClient((r) async => http.Response('[]', 200)));
    final s = SupabaseRemoteStore(client, userId: () => null);
    await expectLater(s.list('bags'), throwsStateError);
  });
}
