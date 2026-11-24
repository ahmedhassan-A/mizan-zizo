import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/secure_mock.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/push_service.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'a@b.c', userId: 'u');
}

class _G implements PushGateway {
  _G(this.p, {this.tok = 'tok-1'});
  final PushPermission p;
  final String? tok;
  int requests = 0;
  @override
  Future<PushPermission> permission() async => p;
  @override
  Future<PushPermission> request() async {
    requests++;
    return p;
  }

  @override
  Future<String?> token() async => tok;
  @override
  Future<void> revokeToken() async {}
  @override
  Stream<Map<String, String>> get messages => const Stream.empty();
}

class _S implements PushTokenStore {
  _S({this.fail = false});
  final bool fail;
  final saved = <String>[];
  @override
  Future<void> register(String t, String secret) async {
    if (fail) throw Exception('net');
    saved.add(t);
  }

  @override
  Future<void> release(String secret) async {}
  @override
  Future<void> touch(String t, String secret) async {}
  @override
  Future<bool> confirm(String t, String secret, String nonce) async => true;
}

class _SC extends _S implements PushChallenger {
  _SC({this.challengeFails = false});
  final bool challengeFails;
  final challenged = <String>[];
  @override
  Future<void> requestChallenge(String token) async {
    challenged.add(token);
    if (challengeFails) throw Exception('fn down');
  }
}

Future<(PushPhase, _G, _S)> _run(_G g, _S s, {bool signedIn = true, bool noStore = false}) async {
  final c = ProviderContainer(overrides: [
    if (signedIn) authProvider.overrideWith(_SignedIn.new),
    pushGatewayProvider.overrideWithValue(g),
    if (!noStore) pushTokenStoreProvider.overrideWithValue(s),
  ]);
  addTearDown(c.dispose);
  await c.read(pushControllerProvider.notifier).enable();
  return (c.read(pushControllerProvider).phase, g, s);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    mockSecureStorage();
  });
  test('الإذن + توكن + حفظ ناجح: registered والتوكن على الخادم', () async {
    final (ph, _, s) = await _run(_G(PushPermission.granted), _S());
    expect(ph, PushPhase.registered);
    expect(s.saved, ['tok-1']);
  });
  test('رفض المستخدم: denied ولا توكن يُحفظ', () async {
    final (ph, _, s) = await _run(_G(PushPermission.denied), _S());
    expect(ph, PushPhase.denied);
    expect(s.saved, isEmpty);
  });
  test('الإعداد الأصلي غير متاح: unavailable بصدق', () async {
    final (ph, _, s) = await _run(_G(PushPermission.unavailable), _S());
    expect(ph, PushPhase.unavailable);
    expect(s.saved, isEmpty);
  });
  test('فشل حفظ التوكن: failed ولا ادعاء بالتسجيل', () async {
    final (ph, _, __) = await _run(_G(PushPermission.granted), _S(fail: true));
    expect(ph, PushPhase.failed);
  });
  test('بلا توكن: failed', () async {
    final (ph, _, s) = await _run(_G(PushPermission.granted, tok: null), _S());
    expect(ph, PushPhase.failed);
    expect(s.saved, isEmpty);
  });
  test('ضيف: لا يُطلب إذن النظام أصلًا', () async {
    final g = _G(PushPermission.granted);
    final (ph, _, s) = await _run(g, _S(), signedIn: false);
    expect(ph, PushPhase.failed);
    expect(g.requests, 0);
    expect(s.saved, isEmpty);
  });
  test('بلا بوابة/مخزن: unavailable', () async {
    final (ph, _, __) = await _run(_G(PushPermission.granted), _S(), noStore: true);
    expect(ph, PushPhase.unavailable);
  });
  test('بعد التسجيل يُطلب نونس التأكيد للتوكن المسجّل (وإلا لا يتأكد جهاز أبدًا)', () async {
    final sc = _SC();
    final (ph, _, __) = await _run(_G(PushPermission.granted), sc);
    expect(ph, PushPhase.registered);
    expect(sc.challenged, ['tok-1']);
  });
  test('فشل طلب التأكيد لا يُفشل التسجيل ولا يُدّعى تأكيد', () async {
    final sc = _SC(challengeFails: true);
    final (ph, _, __) = await _run(_G(PushPermission.granted), sc);
    expect(ph, PushPhase.registered);
    expect(sc.saved, ['tok-1']);
  });
  test('فشل التسجيل: لا يُطلب تأكيد', () async {
    final sc = _SC()..saved;
    final f = _SCfail();
    final (ph, _, __) = await _run(_G(PushPermission.granted), f);
    expect(ph, PushPhase.failed);
    expect(f.challenged, isEmpty);
  });
  test('النبض يطلب التأكيد أيضًا (يعيد المحاولة لو الطلب الأول ضاع)', () async {
    final sc = _SC();
    await pushHeartbeat(_G(PushPermission.granted), sc);
    expect(sc.challenged, ['tok-1']);
  });
}

class _SCfail extends _SC {
  @override
  Future<void> register(String t, String secret) async => throw Exception('net');
}
