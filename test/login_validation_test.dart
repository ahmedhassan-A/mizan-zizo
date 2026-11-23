import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

class _Gw implements AuthGateway {
  int signIns = 0;
  @override
  AuthIdentity? get current => null;
  @override
  Stream<AuthIdentity?> get changes => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) async {
    signIns++;
    throw const AuthFailure('x');
  }

  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String newPassword) async => throw UnimplementedError();
}

void main() {
  testWidgets('invalid form: error shown on the field itself, first invalid field focused, nothing sent', (tester) async {
    final gw = _Gw();
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [authGatewayProvider.overrideWithValue(gw)],
      child: MaterialApp.router(
        theme: MizanTheme.dark(),
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (c, s) => Directionality(textDirection: TextDirection.rtl, child: const LoginScreen())),
        ]),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    final submit = find.byType(FilledButton).first;

    // الإيميل غلط وكلمة السر قصيرة: الخطآن ظاهران، والتركيز على الإيميل (الأول).
    await tester.tap(submit);
    await tester.pump();
    expect(find.text('اكتب إيميل صحيح'), findsOneWidget);
    expect(find.text('كلمة السر ٨ حروف على الأقل'), findsOneWidget);
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields[0].focusNode!.hasFocus, isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/login_errors.png'));

    // إيميل صحيح وكلمة سر قصيرة: التركيز ينتقل لكلمة السر، وخطأ الإيميل اختفى.
    await tester.enterText(find.byType(TextField).first, 'a@example.invalid');
    await tester.pump();
    expect(find.text('اكتب إيميل صحيح'), findsNothing);
    await tester.tap(submit);
    await tester.pump();
    expect(find.text('كلمة السر ٨ حروف على الأقل'), findsOneWidget);
    expect(tester.widgetList<TextField>(find.byType(TextField)).toList()[1].focusNode!.hasFocus, isTrue);
    expect(gw.signIns, 0);
    await tester.pump(const Duration(milliseconds: 100));
  });
}
