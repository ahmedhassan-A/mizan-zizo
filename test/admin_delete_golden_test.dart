import 'support/flutter_paths.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/backup_crypto.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/more/account_panel.dart';
import 'package:mizan/src/features/admin/admin_status_screen.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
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
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}



class _Gw implements AuthGateway, AccountDeleter {
  @override
  AuthIdentity? get current => const AuthIdentity(userId: 'u', email: 'dev@mizan.app');
  @override
  Stream<AuthIdentity?> get changes => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) async => throw UnimplementedError();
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
  Future<void> deleteMyAccount() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  Future<void> boot(WidgetTester t, double scale, Widget home) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final gw = _Gw();
    await t.pumpWidget(ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(gw),
        accountDeleterProvider.overrideWithValue(gw),
        accountDeletionEnabledProvider.overrideWithValue(true),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: Directionality(textDirection: TextDirection.rtl, child: home),
      ),
    ));
    await t.pumpAndSettle();
  }

  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    testWidgets('admin $tag', (t) async {
      await boot(t, s, const AdminStatusScreen());
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/admin_status_$tag.png'));
    });
    testWidgets('admin bottom $tag', (t) async {
      await boot(t, s, const AdminStatusScreen());
      await t.drag(find.byType(ListView), const Offset(0, -5000));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/admin_status_bottom_$tag.png'));
    });
    testWidgets('delete dialog $tag', (t) async {
      await boot(t, s, const Scaffold(body: SingleChildScrollView(child: AccountPanel())));
      await t.tap(find.byKey(const Key('delete-account-entry')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('delete-confirm-field')), 'احذف');
      await t.enterText(find.byKey(const Key('delete-password-field')), 'synthetic-pass');
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/delete_dialog_$tag.png'));
    });
  }
}
