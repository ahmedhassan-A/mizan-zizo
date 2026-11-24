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



Future<void> _pump(WidgetTester tester, Widget screen, List<Override> overrides, {required bool light, Size size = const Size(1536, 2048), double scale = 1.0, bool wide = true}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 2.0;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final body = Scaffold(body: screen);
  await tester.pumpWidget(ProviderScope(
    overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: light ? MizanTheme.light() : MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(textDirection: TextDirection.rtl, child: wide ? ContentWidth(child: body) : body),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('light 768: alerts', (t) async {
    final db = AlertsDb.openAt(':memory:');
    db.upsertRule(AlertRule(id: 'a1', assetCode: 'GOLD_21', kind: AlertKind.threshold, direction: AlertDirection.above,
        thresholdEgp: Decimal.parse('4000'), createdAt: kTestNow.subtract(const Duration(days: 3))));
    await _pump(t, const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)], light: true);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light768_alerts.png'));
  });
  testWidgets('light 768: prices', (t) async {
    await _pump(t, const PricesScreen(), [], light: true);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light768_prices.png'));
  });
  testWidgets('light 768: wallet', (t) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('50'), paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1)));
    db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
    await _pump(t, const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)], light: true);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light768_wallet.png'));
  });
  testWidgets('light 768: jewelry', (t) async {
    await _pump(t, const JewelryScreen(), [], light: true);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light768_jewelry.png'));
  });
  testWidgets('light 768: zakat with input', (t) async {
    await _pump(t, const ZakatScreen(), [], light: true);
    await t.enterText(find.byType(TextField).at(1), '100');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light768_zakat.png'));
  });
  testWidgets('light 768: asset page', (t) async {
    await _pump(t, const AssetScreen(code: 'GOLD_21'), [], light: true);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light768_asset.png'));
  });
  testWidgets('light 768: more', (t) async {
    await _pump(t, const MoreScreen(), [], light: true);
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/light768_more.png'));
  });

  testWidgets('goal save failure at 2x text, 360x640: error visible with the sheet, nothing overflows', (t) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('50'), paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1)));
    db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
    db.connection.execute("CREATE TRIGGER fail_goal_upd BEFORE UPDATE ON goals BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await _pump(t, const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)],
        light: false, size: const Size(720, 1280), scale: 2.0, wide: false);
    await t.scrollUntilVisible(find.text('جهاز'), 200, scrollable: find.byType(Scrollable).first);
    await t.pumpAndSettle();
    await t.tap(find.text('جهاز'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'جديد');
    await t.ensureVisible(find.widgetWithText(FilledButton, 'احفظ الهدف'));
    await t.tap(find.widgetWithText(FilledButton, 'احفظ الهدف'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('save-error')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error')), findsOneWidget);
    expect(db.loadGoals().single.name, 'جهاز');
    expect(t.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/x2_goal_save_failed.png'));
    db.close();
  });

  for (final cfg in [('normal', 1.0, 0.0, 'edit_limit_failed_1x'), ('2x + simulated keyboard', 2.0, 600.0, 'edit_limit_failed_2x_kb')]) {
    testWidgets('edit-limit save failure, inline error with retained input: ${cfg.$1}', (t) async {
      final db = AlertsDb.openAt(':memory:');
      db.upsertRule(AlertRule(id: 'a1', assetCode: 'GOLD_21', kind: AlertKind.threshold, direction: AlertDirection.above,
          thresholdEgp: Decimal.parse('5000'), createdAt: kTestNow.subtract(const Duration(days: 3))));
      await _pump(t, const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)],
          light: false, size: const Size(720, 1280), scale: cfg.$2, wide: false);
      await t.tap(find.textContaining('5,000').first);
      await t.pumpAndSettle();
      if (cfg.$3 > 0) {
        t.view.viewInsets = FakeViewPadding(bottom: cfg.$3);
        addTearDown(t.view.resetViewInsets);
        await t.pumpAndSettle();
      }
      db.connection.execute("CREATE TRIGGER f_upd BEFORE UPDATE ON alerts BEGIN SELECT RAISE(ABORT, 'disk'); END");
      db.connection.execute("CREATE TRIGGER f_ins BEFORE INSERT ON alerts BEGIN SELECT RAISE(ABORT, 'disk'); END");
      await t.enterText(find.byType(TextFormField), '6000');
      await t.tap(find.text('حفظ'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('save-error')), findsOneWidget);
      expect(find.text('6000'), findsOneWidget);
      for (final label in ['حفظ', 'إلغاء']) {
        final r = t.getRect(find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first);
        expect(r.bottom, lessThanOrEqualTo(640 - cfg.$3 / 2 + 0.5), reason: 'زر $label فوق اللوحة');
        expect(r.height, greaterThanOrEqualTo(47.9));
      }
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${cfg.$4}.png'));
      db.close();
    });
  }

  for (final cfg in [('cards', false, 1.0, 'goal_asset_cards'), ('legacy sheet 2x', true, 2.0, 'goal_asset_sheet_legacy_x2')]) {
    testWidgets('per-asset goal: ${cfg.$1}', (t) async {
      final db = PortfolioDb.openAt(':memory:');
      db.upsert(Bag(id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('30'), paidEgpPerGram: Decimal.parse('3000'), boughtAt: DateTime.utc(2026, 10, 1)));
      db.upsert(Bag(id: 'b2', assetCode: 'GOLD_24', weightGrams: Decimal.parse('20'), paidEgpPerGram: Decimal.parse('3500'), boughtAt: DateTime.utc(2026, 10, 2)));
      db.upsertGoal(Goal(id: 'g21', metal: 'GOLD', assetCode: 'GOLD_21', targetGrams: Decimal.parse('50'), name: 'جواز'));
      db.upsertGoal(Goal(id: 'gold', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
      await _pump(t, const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)],
          light: false, size: const Size(720, 1280), scale: cfg.$3, wide: false);
      if (cfg.$2) {
        await t.scrollUntilVisible(find.text('جهاز'), 200, scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
        await t.tap(find.text('جهاز'));
        await t.pumpAndSettle();
      } else {
        await t.scrollUntilVisible(find.text('جهاز'), 200, scrollable: find.byType(Scrollable).first);
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${cfg.$4}.png'));
      db.close();
    });
  }
}
