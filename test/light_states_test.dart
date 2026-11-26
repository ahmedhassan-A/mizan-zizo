import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf']) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
      child: MaterialApp(
        theme: MizanTheme.light(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: home)),
      ),
    );


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('light: alerts active (on and off) and fired tab with unread', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(AlertRule(
        id: 'a1', assetCode: 'GOLD_21', kind: AlertKind.threshold, direction: AlertDirection.above,
        thresholdEgp: Decimal.parse('4000'), lastTriggeredAt: kTestNow.subtract(const Duration(hours: 5)),
        createdAt: kTestNow.subtract(const Duration(days: 3))));
    db.upsertRule(AlertRule(
        id: 'a2', assetCode: 'SILVER_999', kind: AlertKind.changePct, changePct: Decimal.parse('3'),
        basis: AlertBasis.sell, active: false, createdAt: kTestNow.subtract(const Duration(days: 9))));
    db.recordEvent(AlertEvent(id: 'e1', alertId: 'a1', priceEgp: Decimal.parse('5000'), firedAt: kTestNow.subtract(const Duration(hours: 1))));
    await tester.pumpWidget(_app(const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)]));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light_alerts.png'));
    await tester.pumpWidget(_app(const AlertsHome(initialFired: true), [alertsDbProvider.overrideWith((ref) async => db)]));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light_alerts_fired.png'));
  });

  testWidgets('light: wallet with P/L', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsert(Bag(
        id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('50'), paidEgpPerGram: Decimal.parse('3000'),
        makingPaidEgp: Decimal.parse('500'), boughtAt: DateTime.utc(2026, 10, 1), note: ''));
    db.upsert(Bag(
        id: 'b2', assetCode: 'GOLD_18', weightGrams: Decimal.parse('20'), paidEgpPerGram: Decimal.parse('3500'),
        boughtAt: DateTime.utc(2026, 9, 1), note: ''));
    await tester.pumpWidget(_app(const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)]));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light_wallet.png'));
  });

  testWidgets('light: empty wallet shows the rendered coin; hidden above x1.3 text scale', (tester) async {
    tester.view.physicalSize = const Size(780, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(_app(const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)]));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    await tester.runAsync(() async {
      await precacheImage(const AssetImage('assets/3d/coin1.png'), tester.element(find.byType(Image)));
    });
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light_wallet_empty.png'));
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.account_balance_wallet_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('light: zakat with breakdown', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const ZakatScreen(), const []));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pumpAndSettle();
    await tester.tap(find.text('تفصيل الحساب'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light_zakat.png'));
  });
}
