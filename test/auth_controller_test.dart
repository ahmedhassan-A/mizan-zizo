import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';

/// بوابة اختبار في الذاكرة، بتتحقق من سلوك المتحكم (مش من سوبا بيز نفسه).
class _Fake implements AuthGateway {
  AuthIdentity? _cur;
  final _c = StreamController<AuthIdentity?>.broadcast();
  bool confirmRequired = false;
  @override
  AuthIdentity? get current => _cur;
  @override
  Stream<AuthIdentity?> get changes => _c.stream;
  @override
  Future<AuthIdentity> signIn(String e, String p) async {
    if (p != 'right-password') throw const AuthFailure('bad', code: 'invalid_credentials');
    return _cur = AuthIdentity(userId: 'uid-1', email: e);
  }

  @override
  Future<SignUpOutcome> signUp(String e, String p) async => confirmRequired
      ? const SignUpOutcome(needsEmailConfirmation: true)
      : SignUpOutcome(identity: _cur = AuthIdentity(userId: 'uid-2', email: e), needsEmailConfirmation: false);
  @override
  Future<void> signOut() async => _cur = null;
  @override
  Future<void> sendPasswordReset(String email) async {}
  String? newPasswordSet;
  final recovery = StreamController<void>.broadcast();
  @override
  Stream<void> get passwordRecovery => recovery.stream;
  @override
  Future<AuthIdentity> updatePassword(String newPassword) async {
    if (newPassword.length < 8) throw const AuthFailure('weak', code: 'weak_password');
    newPasswordSet = newPassword;
    return AuthIdentity(userId: 'uid-1', email: 'a@example.invalid');
  }
}

void main() {
  ProviderContainer make(_Fake f) {
    final c = ProviderContainer(overrides: [authGatewayProvider.overrideWithValue(f)]);
    addTearDown(c.dispose);
    return c;
  }

  test('بدون بوابة: ضيف وغير مهيأ، والدخول يرفض بصدق', () async {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(authProvider).isGuest, isTrue);
    expect(c.read(authProvider.notifier).isConfigured, isFalse);
    expect(() => c.read(authProvider.notifier).signIn('a@example.invalid', 'x'), throwsA(isA<AuthFailure>()));
    expect(c.read(currentOwnerProvider), 'local');
  });

  test('دخول ناجح: النطاق بمعرّف المستخدم، وخروج يرجع local', () async {
    final c = make(_Fake());
    await c.read(authProvider.notifier).signIn('a@example.invalid', 'right-password');
    expect(c.read(currentOwnerProvider), 'u:uid-1');
    await c.read(authProvider.notifier).signOut();
    expect(c.read(currentOwnerProvider), 'local');
  });

  test('كلمة سر غلط: AuthFailure والحالة تفضل ضيف', () async {
    final c = make(_Fake());
    await expectLater(c.read(authProvider.notifier).signIn('a@example.invalid', 'nope'),
        throwsA(isA<AuthFailure>()));
    expect(c.read(authProvider).isGuest, isTrue);
  });

  test('تسجيل يحتاج تأكيد إيميل: ما يبقاش مسجل دخول', () async {
    final c = make(_Fake()..confirmRequired = true);
    final needs = await c.read(authProvider.notifier).signUp('n@example.invalid', 'right-password');
    expect(needs, isTrue);
    expect(c.read(authProvider).isGuest, isTrue);
  });

  test('جلسة موجودة وقت البناء تتستعاد', () {
    final f = _Fake().._cur = const AuthIdentity(userId: 'uid-9', email: 'z@example.invalid');
    final c = make(f);
    expect(c.read(currentOwnerProvider), 'u:uid-9');
  });
}
