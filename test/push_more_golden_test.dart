import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/secure_mock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/push_service.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطات ذهبية لأهم الشاشات — دليل بصري على التصميم قبل اعتماده.
/// تحميل خط IBM Plex Sans Arabic الحقيقي حتى تُرسم العربية فعليًّا.
Future<void> _loadArabicFonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
    'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  for (final entry in {
    'MaterialIcons': materialIconsPath(),
  }.entries) {
    final loader = services.FontLoader(entry.key)
      ..addFont(File(entry.value).readAsBytes().then((bytes) => bytes.buffer.asByteData()));
    await loader.load();
  }
}

Widget _wrap(Widget child, double scale) {
  return ProviderScope(
    overrides: [
      spotProviderProvider.overrideWithValue(MockProvider()),
      authProvider.overrideWith(_SignedIn.new),
      pushGatewayProvider.overrideWithValue(_G()),
      pushTokenStoreProvider.overrideWithValue(_S()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
    ),
  );
}

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'a@b.c', userId: 'u');
}

class _G implements PushGateway {
  @override
  Future<PushPermission> permission() async => PushPermission.notDetermined;
  @override
  Future<PushPermission> request() async => PushPermission.granted;
  @override
  Future<String?> token() async => 'tok-0123456789abcdef0123';
  @override
  Future<void> revokeToken() async {}
  @override
  Stream<Map<String, String>> get messages => const Stream.empty();
}

class _S implements PushTokenStore {
  @override
  Future<void> register(String t, String secret) async {}
  @override
  Future<void> release(String secret) async {}
  @override
  Future<void> touch(String t, String secret) async {}
  @override
  Future<bool> confirm(String t, String secret, String nonce) async => true;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    mockSecureStorage();
    await _loadArabicFonts();
  });
  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    testWidgets('more with push tile: scrolled bottom $tag', (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_wrap(const MoreScreen(), s));
      await t.pump(const Duration(milliseconds: 300));
      await t.drag(find.byType(ListView).first, const Offset(0, -6000));
      await t.pumpAndSettle();
      if (s == 1.0) expect(find.text('الإشعارات'), findsWidgets);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/push_more_bottom_$tag.png'));
    });
    testWidgets('more with push tile: tile + explainer dialog $tag', (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_wrap(const MoreScreen(), s));
      await t.pump(const Duration(milliseconds: 300));
      await t.scrollUntilVisible(find.byKey(const Key('push-enable')), 300, scrollable: find.byType(Scrollable).first);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('push-enable')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('push-confirm')), findsOneWidget);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/push_dialog_$tag.png'));
    });
  }
}
