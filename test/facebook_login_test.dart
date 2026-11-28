import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

class _Gw implements AuthGateway, OAuthSignIn {
  int google = 0, facebook = 0;
  @override
  AuthIdentity? get current => null;
  @override
  Stream<AuthIdentity?> get changes => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) async => throw const AuthFailure('x');
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String p) async => throw UnimplementedError();
  @override
  Future<void> signInWithGoogle() async => google++;
  @override
  Future<void> signInWithFacebook() async => facebook++;
}

Future<void> _pump(WidgetTester t, _Gw gw, bool fb) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.75;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
    overrides: [authGatewayProvider.overrideWithValue(gw), facebookLoginProvider.overrideWithValue(fb)],
    child: MaterialApp.router(
      theme: MizanTheme.dark(),
      routerConfig: GoRouter(routes: [GoRoute(path: '/', builder: (c, s) => const LoginScreen())]),
    ),
  ));
  await t.pump(const Duration(seconds: 3));
}

void main() {
  setUp(() => UiLang.english = true);
  tearDown(() => UiLang.english = false);

  testWidgets('Facebook button hidden while the gate is off, Google still there', (t) async {
    final gw = _Gw();
    await _pump(t, gw, false);
    expect(find.text('Continue with Google'), findsOneWidget);
    expect(find.byKey(const Key('login-facebook')), findsNothing);
    expect(find.text('Continue with Facebook'), findsNothing);
  });

  testWidgets('gate on: Facebook button shows and calls the Facebook sign-in only', (t) async {
    final gw = _Gw();
    await _pump(t, gw, true);
    expect(find.byKey(const Key('login-facebook')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('login-facebook')));
    await t.tap(find.byKey(const Key('login-facebook')));
    await t.pump(const Duration(milliseconds: 300));
    expect(gw.facebook, 1);
    expect(gw.google, 0);
  });
}
