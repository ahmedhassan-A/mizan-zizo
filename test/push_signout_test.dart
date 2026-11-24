import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
}

class _S implements PushTokenStore {
  _S(this.order, {this.failRemove = false});
  final List<String> order;
  final bool failRemove;
  @override
  Future<void> save(String t) async {}
  @override
  Future<void> remove(String t) async {
    order.add('remove:$t');
    if (failRemove) throw Exception('net');
  }
}

ProviderContainer _c(_Auth a, _G g, _S s) => ProviderContainer(overrides: [
      authGatewayProvider.overrideWithValue(a),
      pushGatewayProvider.overrideWithValue(g),
      pushTokenStoreProvider.overrideWithValue(s),
      signOutHooksProvider.overrideWith((ref) => [() => ref.read(pushUnregisterProvider)()]),
    ]);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  test('الخروج: صف التوكن يُحذف أولًا (والجلسة قائمة) ثم يُبطل عند FCM ثم signOut', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order), _S(a.order));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(authProvider.notifier).signOut();
    expect(a.order, ['remove:device-token-0123456789', 'revoke', 'signOut']);
    expect(c.read(authProvider).isGuest, true);
  });

  test('فشل حذف الصف على الخادم لا يمنع الخروج ولا إبطال FCM', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order), _S(a.order, failRemove: true));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(authProvider.notifier).signOut();
    expect(a.order, ['remove:device-token-0123456789', 'revoke', 'signOut']);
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
    expect(prefs.getString('push.pendingCleanup'), 'device-token-0123456789');
    final later = <String>[];
    await retryPendingPushCleanup(_S(later));
    expect(later, ['remove:device-token-0123456789']);
    expect(prefs.getString('push.pendingCleanup'), isNull);
  });

  test('التسجيل يدوّر التوكن أولًا (إبطال ثم جلب) ولا يعيد توكنًا قديمًا', () async {
    final a = _Auth();
    final c = _c(a, _G(a.order), _S(a.order));
    addTearDown(c.dispose);
    c.read(authProvider);
    await c.read(pushControllerProvider.notifier).enable();
    expect(a.order.first, 'revoke');
  });
}
