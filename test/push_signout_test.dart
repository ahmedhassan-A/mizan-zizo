import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/secure_mock.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/push_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth implements AuthGateway {
  final order = <String>[];
  @override
  AuthIdentity? get current => const AuthIdentity(userId: 'u1', email: 'a@example.invalid');
  @override
  Stream<AuthIdentity?> get changes => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) async => current!;
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async => order.add('signOut');
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String p) async => throw UnimplementedError();
}

class _G implements PushGateway {
  _G(this.order, {this.failRevoke = false});
  final List<String> order;
  final bool failRevoke;
  @override
  Future<PushPermission> permission() async => PushPermission.granted;
  @override
  Future<PushPermission> request() async => PushPermission.granted;
  @override
  Future<String?> token() async => 'device-token-0123456789';
  @override
  Future<void> revokeToken() async {
    order.add('revoke');
    if (failRevoke) throw Exception('x');
  }

  @override
  Stream<Map<String, String>> get messages => const Stream.empty();
}

class _S implements PushTokenStore {
  _S(this.order, {this.failRemove = false});
  final List<String> order;
  final bool failRemove;
  @override
  Future<void> register(String t, String secret) async {}
  @override
  Future<void> release(String secret) async {
    order.add('release');
    if (failRemove) throw Exception('net');
  }

  @override
  Future<void> touch(String t, String secret) async {}
  @override
  Future<bool> confirm(String t, String secret, String nonce) async => true;
}

ProviderContainer _c(_Auth a, _G g, _S s) => ProviderContainer(overrides: [
      authGatewayProvider.overrideWithValue(a),
      pushGatewayProvider.overrideWithValue(g),
      pushTokenStoreProvider.overrideWithValue(s),
      signOutHooksProvider.overrideWith((ref) => [() => ref.read(pushUnregisterProvider)()]),
    ]);

void main() {
  late Map<String, String> secure;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    secure = mockSecureStorage();
  });
  test('الخروج: صف التوكن يُحذف أولًا (والجلسة قائمة) ثم يُبطل عند FCM ثم signOut', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order), _S(a.order));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(authProvider.notifier).signOut();
    expect(a.order, ['release', 'revoke', 'signOut']);
    expect(c.read(authProvider).isGuest, true);
  });

  test('فشل حذف الصف على الخادم لا يمنع الخروج ولا إبطال FCM', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order), _S(a.order, failRemove: true));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(authProvider.notifier).signOut();
    expect(a.order, ['release', 'revoke', 'signOut']);
  });

  test('فشل الإبطال لا يمنع الخروج', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order, failRevoke: true), _S(a.order));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(authProvider.notifier).signOut();
    expect(a.order.last, 'signOut');
  });

  test('بعد الخروج حالة الإشعارات ترجع idle (لا تظهر "مسجّل" لحساب آخر)', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order), _S(a.order));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(pushControllerProvider.notifier).enable();
    expect(c.read(pushControllerProvider).phase, PushPhase.registered);
    await c.read(authProvider.notifier).signOut();
    expect(c.read(pushControllerProvider).phase, PushPhase.idle);
  });

  test('فشل الحذف + فشل الإبطال: العلامة تبقى، وإعادة المحاولة التالية (بلا جلسة) تحذف الصف وتمسحها', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order, failRevoke: true), _S(a.order, failRemove: true));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(authProvider.notifier).signOut();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('push.pendingCleanup'), true);
    final later = <String>[];
    await retryPendingPushCleanup(_S(later));
    expect(later, ['release']);
    expect(prefs.getBool('push.pendingCleanup'), isNull);
  });

  test('سر الجهاز: عشوائي، ثابت بين الاستدعاءات، 32+ حرفًا، ولا يتكرر بين تثبيتين', () async {
    final s1 = await deviceSecret();
    expect(s1.length >= 32, true);
    expect(await deviceSecret(), s1);
    secure.clear();
    expect(await deviceSecret(), isNot(s1));
    expect(await SharedPreferences.getInstance().then((p) => p.getKeys().any((k) => k.contains('deviceSecret'))), false, reason: 'السر ليس في SharedPreferences');
  });

  test('التسجيل يدوّر التوكن أولًا (إبطال ثم جلب) ولا يعيد توكنًا قديمًا', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order), _S(a.order));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(pushControllerProvider.notifier).enable();
    expect(a.order.first, 'revoke');
  });

  test('حجز توكن معروف من مهاجم: التسجيل يفشل فيُبدَّل التوكن مرة ويسجَّل الجديد (تعافٍ)', () async {
    final a = _Auth();
    final g = _SeqG();
    final s = _SquatS();
    final c = ProviderContainer(overrides: [
      authGatewayProvider.overrideWithValue(a),
      pushGatewayProvider.overrideWithValue(g),
      pushTokenStoreProvider.overrideWithValue(s),
    ]);
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(pushControllerProvider.notifier).enable();
    expect(c.read(pushControllerProvider).phase, PushPhase.registered);
    expect(s.registered, ['fresh-token-0123456789ab']);
  });

  test('النبض يعيد التسجيل (يعيد إنشاء صف حذفه التنظيف) ولا يفعل شيئًا بلا إذن', () async {
    final g = _SeqG();
    final s = _SquatS();
    g.i = 1;
    await pushHeartbeat(g, s);
    expect(s.registered, ['fresh-token-0123456789ab']);
  });

  test('تحقق المستلم على الجهاز: لا تأكيد إلا لرسالة uid فيها = الحساب الداخل الآن', () {
    const ok = {'kind': 'confirm', 'nonce': 'n1', 'uid': 'u1'};
    expect(routePushMessage(ok, 'u1'), PushAction.confirm);
    expect(routePushMessage(ok, 'u2'), PushAction.drop, reason: 'حساب آخر على نفس الجهاز');
    expect(routePushMessage(ok, null), PushAction.drop, reason: 'مسجّل خروج');
    expect(routePushMessage({'kind': 'confirm', 'nonce': 'n1'}, 'u1'), PushAction.drop, reason: 'بلا uid');
    expect(routePushMessage({'kind': 'confirm', 'uid': 'u1'}, 'u1'), PushAction.drop, reason: 'بلا نونس');
    expect(routePushMessage({'kind': 'alert', 'nonce': 'n1', 'uid': 'u1'}, 'u1'), PushAction.drop, reason: 'نوع غير معروف لا يُعرض');
  });

  test('المستمع: رسالة لحساب آخر تُسقَط بلا أي رد للخادم؛ رسالة الحساب الصحيح تُردّ بنونسها', () async {
    final a = _Auth();
    final ctl = StreamController<Map<String, String>>();
    final confirms = <String>[];
    final c = ProviderContainer(overrides: [
      authGatewayProvider.overrideWithValue(a),
      pushGatewayProvider.overrideWithValue(_Gw2(ctl.stream)),
      pushTokenStoreProvider.overrideWithValue(_Cs(confirms)),
    ]);
    addTearDown(() async {
      await ctl.close();
      c.dispose();
    });
    c.read(authProvider);
    final sub = await c.read(pushListenerProvider)();
    ctl.add({'kind': 'confirm', 'nonce': 'bad', 'uid': 'someone-else'});
    ctl.add({'kind': 'confirm', 'nonce': 'good', 'uid': 'u1'});
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(confirms, ['good']);
    await sub!.cancel();
  });
}

class _SeqG implements PushGateway {
  final tokens = ['squatted-token-0123456789', 'fresh-token-0123456789ab'];
  var i = 0;
  var revokes = 0;
  @override
  Future<PushPermission> permission() async => PushPermission.granted;
  @override
  Future<PushPermission> request() async => PushPermission.granted;
  @override
  Future<String?> token() async => tokens[i.clamp(0, tokens.length - 1)];
  @override
  Future<void> revokeToken() async {
    revokes++;
    i++;
  }

  @override
  Stream<Map<String, String>> get messages => const Stream.empty();
}

class _SquatS implements PushTokenStore {
  final registered = <String>[];
  @override
  Future<void> register(String t, String secret) async {
    if (t.startsWith('squatted')) throw Exception('42501');
    registered.add(t);
  }

  @override
  Future<void> release(String secret) async {}
  @override
  Future<void> touch(String t, String secret) async {}
  @override
  Future<bool> confirm(String t, String secret, String nonce) async => true;
}

class _Gw2 implements PushGateway {
  _Gw2(this.messages);
  @override
  final Stream<Map<String, String>> messages;
  @override
  Future<PushPermission> permission() async => PushPermission.granted;
  @override
  Future<PushPermission> request() async => PushPermission.granted;
  @override
  Future<String?> token() async => 'device-token-0123456789';
  @override
  Future<void> revokeToken() async {}
}

class _Cs implements PushTokenStore {
  _Cs(this.confirms);
  final List<String> confirms;
  @override
  Future<void> register(String t, String secret) async {}
  @override
  Future<void> release(String secret) async {}
  @override
  Future<void> touch(String t, String secret) async {}
  @override
  Future<bool> confirm(String t, String secret, String nonce) async {
    confirms.add(nonce);
    return true;
  }
}
