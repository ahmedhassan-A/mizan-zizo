import 'package:riverpod/misc.dart' show Override;
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'dart:io';
import 'flutter_test_config.dart' show kTestNow;
import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/jewelry/jewelry_screen.dart';
import 'package:mizan/src/features/prices/asset_screen.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';

import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/features/prices/prices_screen.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/flutter_paths.dart';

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


Future<void> _pumpAt768(WidgetTester tester, Widget screen, List<Override> overrides) async {
  tester.view.physicalSize = const Size(1536, 2048);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(textDirection: TextDirection.rtl, child: ContentWidth(child: Scaffold(body: screen))),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('768x1024: alerts', (tester) async {
    final db = AlertsDb.openAt(':memory:');
    db.upsertRule(AlertRule(
      id: 'a1', assetCode: 'GOLD_21', kind: AlertKind.threshold, direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('4000'), createdAt: kTestNow.subtract(const Duration(days: 3))));
    await _pumpAt768(tester, const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)]);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tablet768_alerts.png'));
  });

  testWidgets('768x1024: more', (tester) async {
    await _pumpAt768(tester, const MoreScreen(), []);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tablet768_more.png'));
  });

  testWidgets('768x1024: prices', (tester) async {
    await _pumpAt768(tester, const PricesScreen(), []);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tablet768_prices.png'));
  });

  testWidgets('768x1024: wallet', (tester) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('50'), paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1)));
    db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
    await _pumpAt768(tester, const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)]);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tablet768_wallet.png'));
  });

  testWidgets('ContentWidth: wide screen is capped at kMaxContentWidth and centered; phone width is unchanged', (tester) async {
    Future<Size> sizeAt(double w) async {
      tester.view.physicalSize = Size(w * 2, 2000);
      tester.view.devicePixelRatio = 2.0;
      await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        home: const ContentWidth(child: SizedBox.expand(key: Key('inner'))),
      ));
      return tester.getSize(find.byKey(const Key('inner')));
    }

    addTearDown(tester.view.reset);
    expect((await sizeAt(390)).width, 390);
    expect((await sizeAt(768)).width, kMaxContentWidth);
    final r = tester.getRect(find.byKey(const Key('inner')));
    expect(r.center.dx, closeTo(384, 0.5));
  });

  testWidgets('768x1024: zakat (with input)', (tester) async {
    await _pumpAt768(tester, const ZakatScreen(), []);
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tablet768_zakat.png'));
  });

  testWidgets('768x1024: jewelry', (tester) async {
    await _pumpAt768(tester, const JewelryScreen(), []);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tablet768_jewelry.png'));
  });

  testWidgets('768x1024: asset page', (tester) async {
    await _pumpAt768(tester, const AssetScreen(code: 'GOLD_21'), []);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/tablet768_asset.png'));
  });

  // خط 2x على شاشة 360x640: التمرير إلى آخر الصفحة بلا استثناء وكل زر/حقل ظاهر بعد التمرير ≥ 48.
  Future<void> largeTextReach(WidgetTester tester, Widget screen, List<Override> overrides) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: screen)),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    final sc = find.byType(Scrollable);
    if (sc.evaluate().isNotEmpty) {
      for (var i = 0; i < 25; i++) {
        await tester.drag(sc.first, const Offset(0, -400));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2)).catchError((_) => 0);
    }
    expect(tester.takeException(), isNull);
    final buttons = find.byWidgetPredicate((w) => w is ButtonStyleButton);
    for (final b in buttons.evaluate()) {
      final r = tester.getRect(find.byWidget(b.widget));
      if (r.bottom > 0 && r.top < 640) expect(r.height, greaterThanOrEqualTo(47.9), reason: 'زر أقصر من 48');
    }
    for (final t in find.byType(TextField).evaluate()) {
      final r = tester.getRect(find.byWidget(t.widget));
      if (r.bottom > 0 && r.top < 640) expect(r.height, greaterThanOrEqualTo(47.9), reason: 'حقل أقصر من 48');
    }
  }

  testWidgets('خط 2x: jewelry', (tester) async => largeTextReach(tester, const JewelryScreen(), []));
  testWidgets('خط 2x: asset page', (tester) async => largeTextReach(tester, const AssetScreen(code: 'GOLD_21'), []));
  testWidgets('خط 2x: prices', (tester) async => largeTextReach(tester, const PricesScreen(), []));
  testWidgets('خط 2x: more', (tester) async => largeTextReach(tester, const MoreScreen(), []));
  testWidgets('خط 2x: alerts', (tester) async {
    final db = AlertsDb.openAt(':memory:');
    await largeTextReach(tester, const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)]);
  });
  testWidgets('خط 2x: wallet with data', (tester) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('50'), paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1)));
    db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
    await largeTextReach(tester, const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)]);
  });
}
