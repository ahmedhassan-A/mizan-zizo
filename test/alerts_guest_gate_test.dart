import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

class _Unlocked extends LockController {
  @override
  LockState build() => LockState(enabled: false, hasPin: false, isLocked: false);
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async {
    await _fonts();
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
  });

  Future<ProviderContainer> pumpApp(WidgetTester tester, {required bool signedIn}) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final portfolioDb = PortfolioDb.openAt(':memory:');
    final alertsDb = AlertsDb.openAt(':memory:');
    addTearDown(portfolioDb.close);
    addTearDown(alertsDb.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Unlocked()),
        if (signedIn) authProvider.overrideWith(_SignedIn.new),
        spotProviderProvider.overrideWithValue(MockProvider()),
        portfolioDbProvider.overrideWith((ref) async => portfolioDb),
        alertsDbProvider.overrideWith((ref) async => alertsDb),
      ],
      child: const MizanApp(),
    ));
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(MizanApp)));
  }

  GoRouter routerOf(WidgetTester tester) =>
      GoRouter.of(tester.element(find.byType(Scaffold).first));

  group('بوابة التنبيهات للضيف (قرار المالك 23 نوفمبر: تسجيل دخول زي المحفظة)', () {
    testWidgets('الضيف يرى البوابة بلا وصول للتنبيهات؛ «كمّل كضيف» يسجل التخطي ويعود للرئيسية',
        (tester) async {
      final container = await pumpApp(tester, signedIn: false);
      routerOf(tester).go('/alerts');
      await tester.pumpAndSettle();

      expect(find.text('التنبيهات محتاجة حساب'), findsOneWidget);
      expect(find.text('سجل الدخول'), findsOneWidget);
      expect(find.text('كمّل كضيف'), findsOneWidget);
      expect(find.byType(AlertsHome), findsNothing,
          reason: 'لا وصول محلي للضيف لإنشاء التنبيهات');

      await tester.tap(find.text('كمّل كضيف'));
      await tester.pumpAndSettle();
      expect(container.read(loginReminderDismissedProvider), contains('alerts'),
          reason: 'التخطي يُسجل مثل المحفظة فلا يتكرر التذكير في الجلسة');
      expect(routerOf(tester).state.uri.toString(), '/');
    });

    testWidgets('«سجل الدخول» من بوابة التنبيهات يفتح شاشة الدخول', (tester) async {
      await pumpApp(tester, signedIn: false);
      routerOf(tester).go('/alerts');
      await tester.pumpAndSettle();
      await tester.tap(find.text('سجل الدخول'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(routerOf(tester).state.uri.toString(), '/login');
    });

    testWidgets('المسجل يصل للتنبيهات مباشرة بلا بوابة', (tester) async {
      await pumpApp(tester, signedIn: true);
      routerOf(tester).go('/alerts');
      await tester.pumpAndSettle();
      expect(find.byType(AlertsHome), findsOneWidget);
      expect(find.text('التنبيهات محتاجة حساب'), findsNothing);
    });

    testWidgets('تكافؤ المحفظة القائم: بوابتها تسجل التخطي بنفس الأسلوب', (tester) async {
      final container = await pumpApp(tester, signedIn: false);
      routerOf(tester).go('/wallet');
      await tester.pumpAndSettle();
      expect(find.text('محفظتك محتاجة حساب'), findsOneWidget);
      await tester.tap(find.text('كمّل كضيف'));
      await tester.pumpAndSettle();
      expect(container.read(loginReminderDismissedProvider), contains('wallet'));
      expect(routerOf(tester).state.uri.toString(), '/');
    });
  });
}
