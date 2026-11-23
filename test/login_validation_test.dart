import 'dart:async';

import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/flutter_paths.dart';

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

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
    'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

Future<void> _show(WidgetTester tester, _Gw gw, Size px, double dpr, double scale) async {
  tester.view.physicalSize = px;
  tester.view.devicePixelRatio = dpr;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [authGatewayProvider.overrideWithValue(gw)],
    child: MaterialApp.router(
      theme: MizanTheme.dark(),
      builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
      routerConfig: GoRouter(routes: [
        GoRoute(path: '/', builder: (c, s) => Directionality(textDirection: TextDirection.rtl, child: const LoginScreen())),
      ]),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(_fonts);
  testWidgets('narrow screen + 2x text: errors wrap, no overflow, real Arabic font', (tester) async {
    await _show(tester, _Gw(), const Size(720, 1400), 2.0, 2.0);
    await tester.tap(find.byType(FilledButton).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/login_errors_large.png'));
  });
  testWidgets('invalid form: error shown on the field itself, first invalid field focused, nothing sent', (tester) async {
    final gw = _Gw();
    await _show(tester, gw, const Size(780, 1688), 2.0, 1.0);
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
