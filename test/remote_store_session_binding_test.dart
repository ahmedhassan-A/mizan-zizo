import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mizan/src/data/supabase_remote_store.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ربط المخزن البعيد بمالك واحد: لا نداء بجلسة حساب آخر، وتُرمى النتيجة إن تبدّلت الجلسة أثناء النداء.
/// (الخادم يأخذ owner من auth.uid() وقت الطلب؛ هذا حارس عميل إضافي، لا تغيير في الخادم ولا اتصال حي.)
String jwt(String sub) => '${base64Url.encode(utf8.encode('{"alg":"none"}'))}.${base64Url.encode(utf8.encode('{"sub":"$sub"}'))}.sig';

void main() {
  late List<http.Request> seen;
  late String uid;
  late void Function() onRequest;
  late Duration delay;
  late String token;
  const snapshot = {'bags': [], 'goals': [], 'alerts': [], 'sales': [], 'zakat_records': [], 'tombstones': [], 'complete': true};
  Object body = snapshot;

  SupabaseRemoteStore make({String? bound, Duration timeout = const Duration(seconds: 5)}) {
    final client = SupabaseClient('https://example.supabase.co', 'publishable-key-for-test',
        httpClient: MockClient((req) async {
          seen.add(req);
          onRequest();
          if (delay > Duration.zero) await Future<void>.delayed(delay);
          return http.Response(jsonEncode(body), 200, request: req, headers: {'content-type': 'application/json'});
        }));
    final base = SupabaseRemoteStore(client, currentUid: () => uid, currentToken: () => token, timeout: timeout);
    return bound == null ? base : base.boundTo(bound);
  }

  setUp(() {
    seen = [];
    uid = 'A';
    token = jwt('A');
    onRequest = () {};
    delay = Duration.zero;
    body = snapshot;
  });

  test('جلسة المالك نفسه: pull وpush يعملان', () async {
    final s = make(bound: 'u:A');
    expect((await s.pull()).complete, isTrue);
    body = {'ok': true, 'revs': []};
    expect((await s.push([])).ok, isTrue);
  });

  test('الجلسة الحالية لحساب آخر قبل النداء: يُرفض بلا أي طلب', () async {
    final s = make(bound: 'u:A');
    uid = 'B';
    await expectLater(s.pull(), throwsA(isA<StateError>().having((e) => e.message, 'm', contains('before-pull'))));
    expect(seen, isEmpty, reason: 'لا طلب خرج بجلسة B');
  });

  test('push بحساب آخر قبل النداء: يُرفض بلا طلب', () async {
    final s = make(bound: 'u:A');
    uid = 'B';
    final op = PushOp('bags', PushOpKind.insert, 'b1', row: {'asset_code': 'GOLD_21'});
    await expectLater(s.push([op]), throwsA(isA<StateError>().having((e) => e.message, 'm', contains('before-push'))));
    expect(seen, isEmpty);
  });

  test('تبدّل الجلسة أثناء pull: اللقطة تُرمى كلها', () async {
    final s = make(bound: 'u:A');
    onRequest = () => uid = 'B';
    await expectLater(s.pull(), throwsA(isA<StateError>().having((e) => e.message, 'm', contains('during-pull'))));
  });

  test('تبدّل الجلسة أثناء push: لا revs تُسجَّل (استثناء)', () async {
    final s = make(bound: 'u:A');
    body = {'ok': true, 'revs': [{'tbl': 'bags', 'id': 'b1', 'rev': 3}]};
    onRequest = () => uid = 'B';
    final op = PushOp('bags', PushOpKind.insert, 'b1', row: {'asset_code': 'GOLD_21'});
    await expectLater(s.push([op]), throwsA(isA<StateError>().having((e) => e.message, 'm', contains('during-push'))));
  });

  test('نداء معلّق يتجاوز المهلة: TimeoutException', () async {
    final s = make(bound: 'u:A', timeout: const Duration(milliseconds: 50));
    delay = const Duration(milliseconds: 400);
    await expectLater(s.pull(), throwsA(isA<TimeoutException>()));
  });

  test('غير مربوط: السلوك القديم كما هو (لا فحص جلسة)', () async {
    final s = make();
    uid = 'whoever';
    expect((await s.pull()).complete, isTrue);
  });

  test('الطلب يحمل التوكن الملتقط صراحةً حتى لو تبدّلت الجلسة بعد الالتقاط', () async {
    final s = make(bound: 'u:A');
    onRequest = () {
      uid = 'B';
      token = jwt('B');
    };
    final f = s.pull();
    await expectLater(f, throwsA(isA<StateError>()));
    expect(seen.single.headers['Authorization'], 'Bearer ${jwt('A')}', reason: 'لا يخرج بتوكن B');
  });

  test('push: الحزمة تخرج بتوكن A الملتقط وحده', () async {
    final s = make(bound: 'u:A');
    body = {'ok': true, 'revs': []};
    await s.push([PushOp('bags', PushOpKind.insert, 'b1', row: {'asset_code': 'GOLD_21'})]);
    expect(seen.single.headers['Authorization'], 'Bearer ${jwt('A')}');
  });

  test('جلسة uid=A لكن التوكن sub=B: يُرفض بلا طلب', () async {
    final s = make(bound: 'u:A');
    token = jwt('B');
    await expectLater(s.pull(), throwsA(isA<StateError>()));
    expect(seen, isEmpty);
  });

  test('توكن غير JWT: يُرفض بلا طلب', () async {
    final s = make(bound: 'u:A');
    token = 'opaque';
    await expectLater(s.pull(), throwsA(isA<StateError>()));
    expect(seen, isEmpty);
  });
}
