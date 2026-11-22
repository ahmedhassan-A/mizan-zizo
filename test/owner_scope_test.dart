import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_state.dart';

class _Signed extends AuthController {
  _Signed(this.s);
  final AuthState s;
  @override
  AuthState build() => s;
}

/// نطاق المالك: ضيف = local، ومسجل = معرف يحمل هويته فعلًا (كان نصًّا حرفيًّا بلا استبدال).
void main() {
  String owner(AuthState s) {
    final c = ProviderContainer(overrides: [authProvider.overrideWith(() => _Signed(s))]);
    addTearDown(c.dispose);
    return c.read(currentOwnerProvider);
  }

  test('ضيف: local', () => expect(owner(const AuthState()), 'local'));

  test('مستخدمان مختلفان لا يشتركان في نفس النطاق', () {
    final a = owner(const AuthState(status: AuthStatus.signedIn, email: 'a@example.com', userId: 'id-a'));
    final b = owner(const AuthState(status: AuthStatus.signedIn, email: 'b@example.com', userId: 'id-b'));
    expect(a, 'u:id-a');
    expect(b, 'u:id-b');
    expect(a, isNot(b));
  });
}
