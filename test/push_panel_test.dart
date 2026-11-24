import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/secure_mock.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/push_service.dart';
import 'package:mizan/src/features/more/push_panel.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/flutter_paths.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'a@b.c', userId: 'u');
}

class _G implements PushGateway {
  int requests = 0;
  @override
  Future<PushPermission> permission() async => PushPermission.notDetermined;
  @override
  Future<PushPermission> request() async {
    requests++;
    return PushPermission.granted;
  }

  @override
  Future<String?> token() async => 'tok';
  @override
  Future<void> revokeToken() async {}
  @override
  Stream<Map<String, String>> get messages => const Stream.empty();
}

class _S implements PushTokenStore {
  final saved = <String>[];
  @override
  Future<void> register(String t, String secret) async => saved.add(t);
  @override
  Future<void> release(String secret) async {}
  @override
  Future<void> touch(String t, String secret) async {}
  @override
  Future<bool> confirm(String t, String secret, String nonce) async => true;
}

Future<void> _fonts() async {
  final l = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['Regular', 'Medium', 'SemiBold']) {
    l.addFont(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await l.load();
  final m = services.FontLoader('MaterialIcons')..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await m.load();
}

Widget _host(_G g, _S s, double scale, {bool signedIn = true}) => ProviderScope(
      overrides: [
        if (signedIn) authProvider.overrideWith(_SignedIn.new),
        pushGatewayProvider.overrideWithValue(g),
        pushTokenStoreProvider.overrideWithValue(s),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: PushPanel())),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    mockSecureStorage();
    await _fonts();
  });

  testWidgets('بدون بوابة: لا شيء يظهر', (t) async {
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
      debugShowCheckedModeBanner: false,theme: MizanTheme.dark(), home: const Scaffold(body: PushPanel())),
    ));
    expect(find.byKey(const Key('push-enable')), findsNothing);
  });

  testWidgets('ضيف: معطّل ولا يُطلب إذن', (t) async {
    final g = _G();
    await t.pumpWidget(_host(g, _S(), 1, signedIn: false));
    await t.tap(find.byKey(const Key('push-enable')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('push-confirm')), findsNothing);
    expect(g.requests, 0);
  });

  testWidgets('الشرح أولًا: "مش دلوقتي" لا يطلب إذن، "كمّل" يسجّل بصدق (بدون ادعاء مرسل)', (t) async {
    final g = _G();
    final s = _S();
    await t.pumpWidget(_host(g, s, 1));
    await t.tap(find.byKey(const Key('push-enable')));
    await t.pumpAndSettle();
    await t.tap(find.text('مش دلوقتي'));
    await t.pumpAndSettle();
    expect(g.requests, 0);
    await t.tap(find.byKey(const Key('push-enable')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('push-confirm')));
    await t.pumpAndSettle();
    expect(g.requests, 1);
    expect(s.saved, ['tok']);
    expect(find.textContaining('إرسال الإشعارات لسه مش شغّال'), findsOneWidget);
  });

  for (final sc in [1.0, 2.0]) {
    testWidgets('push panel pixels x$sc', (t) async {
      t.view.physicalSize = const Size(780, 600);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_host(_G(), _S(), sc));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/push_panel_x${sc.toInt()}.png'));
    });
  }
}
