import '../test/support/flutter_paths.dart';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:decimal/decimal.dart';
import 'package:mizan/src/app.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart' show kMaxContentWidth;
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'synthetic@example.invalid', userId: 'synthetic-user');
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
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{if (Platform.environment['WT_LIGHT'] == '1') 'settings.theme': 'light'});
  setUp(() async {
    await _fonts();
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
  });

  testWidgets('walkthrough capture of the REAL app shell (no APK, real fonts, mock prices)', (tester) async {
    final scale = double.parse(Platform.environment['WT_SCALE'] ?? '1.0');
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final portfolioDb = PortfolioDb.openAt(':memory:');
    final alertsDb = AlertsDb.openAt(':memory:');
    addTearDown(portfolioDb.close);
    addTearDown(alertsDb.close);
    final authed = Platform.environment['WT_AUTH'] == '1';
    if (authed) {
      portfolioDb.upsert(Bag(id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('10'), paidEgpPerGram: Decimal.parse('3000'), boughtAt: DateTime(2026, 5, 1), note: 'synthetic'));
      portfolioDb.upsert(Bag(id: 'b2', assetCode: 'GOLD_18', weightGrams: Decimal.parse('4.5'), paidEgpPerGram: Decimal.parse('2500'), boughtAt: DateTime(2026, 8, 1), makingPaidEgp: Decimal.parse('150')));
      alertsDb.upsertRule(AlertRule(id: 'r1', assetCode: 'GOLD_21', kind: AlertKind.threshold, direction: AlertDirection.above, thresholdEgp: Decimal.parse('4000'), basis: AlertBasis.raw, cooldownMin: 60, active: true));
    }
    final container = ProviderContainer(overrides: [
      if (authed) authProvider.overrideWith(_SignedIn.new),
      lockProvider.overrideWith(() => _Unlocked()),
      spotProviderProvider.overrideWithValue(MockProvider()),
      portfolioDbProvider.overrideWith((ref) async => portfolioDb),
      alertsDbProvider.overrideWith((ref) async => alertsDb),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const MizanApp()));
    await tester.pumpAndSettle();
    final out = Platform.environment['WT_OUT'] ?? '/tmp/wt';
    Directory(out).createSync(recursive: true);
    var n = 0;
    Future<void> shot(String name) async {
      await tester.pumpAndSettle();
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
      await tester.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 1.0);
        final bd = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/${(++n).toString().padLeft(2, '0')}_$name.png').writeAsBytesSync(bd!.buffer.asUint8List());
      });
    }
    final router = container.read(appRouterProvider);
    Future<void> go(String p, String name) async {
      router.go(p);
      await tester.pumpAndSettle();
      await shot(name);
    }
    await shot('home');
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
    await shot('drawer_open');
    await tester.tap(find.byKey(const Key('drawer-converter')));
    await tester.pumpAndSettle();
    await shot('converter_usd_to_egp');
    await tester.tap(find.byKey(const Key('converter-swap')));
    await tester.pumpAndSettle();
    await shot('converter_swapped');
    router.go('/');
    await tester.pumpAndSettle();
    await go('/prices', 'prices_gold');
    for (final seg in ['فضة', 'عملات']) {
      final f = find.text(seg);
      if (f.evaluate().isNotEmpty) {
        await tester.tap(f.first);
        await tester.pumpAndSettle();
        await shot('prices_$seg');
      }
    }
    await go('/prices/USD', 'asset_USD');
    await go('/prices/GOLD_21', 'asset_GOLD_21');
    await go('/wallet', 'wallet');
    await go('/alerts', 'alerts');
    await go('/more', 'more_top');
    final sc = find.byType(Scrollable);
    if (sc.evaluate().isNotEmpty) {
      await tester.drag(sc.first, const Offset(0, -2500));
      await shot('more_scrolled_bottom');
    }
    await go('/zakat', 'zakat');
    await go('/compare', 'compare');
    await go('/jewelry', 'jewelry');
    await go('/legal/privacy', 'legal_privacy');
    // English / LTR pass over the same shell
    await go('/more', 'en_switch_more');
    await tester.tap(find.byKey(const Key('language-en')));
    await tester.pumpAndSettle();
    await shot('en_more_after_switch');
    await go('/', 'en_home');
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
    await shot('en_drawer');
    await tester.tap(find.byKey(const Key('drawer-converter')));
    await tester.pumpAndSettle();
    await shot('en_converter');
    await go('/prices', 'en_prices');
    await tester.tap(find.text('Currencies'));
    await tester.pumpAndSettle();
    await shot('en_prices_currencies');
    await go('/prices/USD', 'en_asset_USD');
    await go('/alerts', 'en_alerts');
    await go('/settings', 'en_settings');
    await go('/zakat', 'en_zakat');
    await go('/compare', 'en_compare');
    await go('/jewelry', 'en_jewelry');
    await go('/wallet', 'en_wallet');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -3000));
    await shot('en_wallet_bottom');
    final sortBtn = find.text('By value');
    if (sortBtn.evaluate().isNotEmpty) {
      await tester.ensureVisible(sortBtn.first);
      await tester.pumpAndSettle();
      await tester.tap(sortBtn.first, warnIfMissed: false);
      await tester.pumpAndSettle();
      await shot('en_wallet_sort_by_value_tapped');
    }
    await go('/', 'en_home_again');
    tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await tester.pumpAndSettle();
    await tester.drag(find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).first, const Offset(0, -2000));
    await shot('en_drawer_scrolled_bottom');
    await tester.tap(find.text('Terms of use'));
    await tester.pumpAndSettle();
    await shot('en_drawer_terms_tapped');
    await go('/more', 'en_more_top2');
    final sc2 = find.byType(Scrollable);
    await tester.drag(sc2.first, const Offset(0, -2500));
    await shot('en_more_bottom');

  });
}
