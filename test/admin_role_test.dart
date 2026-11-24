import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/admin/admin_status_screen.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'a@b.c', userId: 'u');
}

class _Chk implements AdminRoleChecker {
  _Chk(this.r);
  final Future<bool> Function() r;
  int calls = 0;
  @override
  Future<bool> isAdmin() {
    calls++;
    return r();
  }
}

Future<bool> _access(List<dynamic> o) async {
  final c = ProviderContainer(overrides: List.castFrom(o));
  addTearDown(c.dispose);
  c.listen(adminAccessProvider, (_, __) {});
  await c.read(adminRoleProvider.future);
  return c.read(adminAccessProvider);
}

void main() {
  test('الافتراضي بلا checker: مقفول', () async => expect(await _access([]), isFalse));

  test('ضيف: false ولا يُسأل الخادم أصلًا', () async {
    final k = _Chk(() async => true);
    expect(await _access([adminRoleCheckerProvider.overrideWithValue(k)]), isFalse);
    expect(k.calls, 0);
  });

  test('داخل + الخادم يقول true: مفتوح', () async {
    final k = _Chk(() async => true);
    expect(await _access([authProvider.overrideWith(_SignedIn.new), adminRoleCheckerProvider.overrideWithValue(k)]), isTrue);
  });

  test('داخل + الخادم يقول false: مقفول', () async {
    final k = _Chk(() async => false);
    expect(await _access([authProvider.overrideWith(_SignedIn.new), adminRoleCheckerProvider.overrideWithValue(k)]), isFalse);
  });

  test('خطأ شبكة/دالة غير موجودة: فشل مغلق', () async {
    final k = _Chk(() async => throw Exception('function not found'));
    expect(await _access([authProvider.overrideWith(_SignedIn.new), adminRoleCheckerProvider.overrideWithValue(k)]), isFalse);
  });
}
