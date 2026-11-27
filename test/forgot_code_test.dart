import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/auth/forgot_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

class _CodeGw implements AuthGateway, RecoveryCodeAuth {
  AuthIdentity? _cur;
  final _c = StreamController<AuthIdentity?>.broadcast();
  final sent = <String>[];
  final attempts = <List<String>>[];
  static const goodCode = '123456';
  @override
  AuthIdentity? get current => _cur;
  @override
  Stream<AuthIdentity?> get changes => _c.stream;
  @override
  Future<AuthIdentity> signIn(String e, String p) async => throw UnimplementedError();
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendPasswordReset(String email) async => sent.add(email);
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String p) async => throw UnimplementedError();
  @override
  Future<AuthIdentity> resetWithCode(String email, String code, String pw) async {
    attempts.add([email, code, pw]);
    if (code != goodCode) throw const AuthFailure('bad', code: 'otp_expired');
    return AuthIdentity(userId: 'u1', email: email);
  }
}

Widget _app(_CodeGw gw, {bool on = true}) => ProviderScope(
      overrides: [authGatewayProvider.overrideWithValue(gw), recoveryByCodeProvider.overrideWithValue(on)],
      child: MaterialApp.router(
        theme: MizanTheme.dark(),
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, _) => const ForgotPasswordScreen()),
          GoRoute(path: '/login', builder: (_, _) => const Scaffold(body: Text('login'))),
        ], initialLocation: '/'),
      ),
    );

void main() {
  setUp(() => UiLang.english = true);
  tearDown(() => UiLang.english = false);
  testWidgets('كود الإيميل: يظهر حقل الكود بعد الإرسال، كود غلط يفشل، الصحيح يغيّر كلمة السر ويدخل', (t) async {
    final gw = _CodeGw();
    await t.pumpWidget(_app(gw));
    await t.pumpAndSettle();
    expect(find.text('Send recovery code'), findsOneWidget);
    expect(find.byKey(const Key('forgot-code')), findsNothing);
    await t.enterText(find.byType(TextField).first, 'a@example.invalid');
    await t.tap(find.text('Send recovery code'));
    await t.pumpAndSettle();
    expect(gw.sent, ['a@example.invalid']);
    expect(find.byKey(const Key('forgot-code')), findsOneWidget);
    expect(find.text('Send a new code'), findsOneWidget);

    // حقول ناقصة/قصيرة: لا استدعاء للخادم
    await t.ensureVisible(find.byKey(const Key('forgot-confirm')));
    await t.tap(find.byKey(const Key('forgot-confirm')));
    await t.pumpAndSettle();
    expect(gw.attempts, isEmpty);
    expect(find.text('Enter the code from the email (digits only).'), findsOneWidget);
    expect(find.text('The password must be at least 8 characters.'), findsOneWidget);

    // كلمتان مختلفتان
    await t.enterText(find.byKey(const Key('forgot-code')), '123456');
    await t.enterText(find.byKey(const Key('forgot-new-password')), 'newpass123');
    await t.enterText(find.byKey(const Key('forgot-again')), 'other1234');
    await t.tap(find.byKey(const Key('forgot-confirm')));
    await t.pumpAndSettle();
    expect(gw.attempts, isEmpty);
    expect(find.text('The two passwords do not match.'), findsOneWidget);

    // كود غلط
    await t.enterText(find.byKey(const Key('forgot-code')), '999999');
    await t.enterText(find.byKey(const Key('forgot-again')), 'newpass123');
    await t.tap(find.byKey(const Key('forgot-confirm')));
    await t.pumpAndSettle();
    expect(gw.attempts.single, ['a@example.invalid', '999999', 'newpass123']);
    expect(find.textContaining('wrong or expired'), findsOneWidget);
    expect(find.text('login'), findsNothing);

    // الكود الصحيح
    await t.enterText(find.byKey(const Key('forgot-code')), '123456');
    await t.tap(find.byKey(const Key('forgot-confirm')));
    await t.pumpAndSettle();
    expect(gw.attempts.last, ['a@example.invalid', '123456', 'newpass123']);
    final c = ProviderScope.containerOf(t.element(find.byType(Scaffold).first));
    expect(c.read(authProvider).status, AuthStatus.signedIn);
  });

  testWidgets('البوابة مقفولة: بدون RECOVERY_BY_CODE يبقى مسار الرابط القديم ولا يظهر حقل الكود', (t) async {
    final gw = _CodeGw();
    await t.pumpWidget(_app(gw, on: false));
    await t.pumpAndSettle();
    expect(find.text('Send recovery link'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'a@example.invalid');
    await t.tap(find.text('Send recovery link'));
    await t.pumpAndSettle();
    expect(gw.sent, ['a@example.invalid']);
    expect(find.byKey(const Key('forgot-code')), findsNothing);
  });
}
