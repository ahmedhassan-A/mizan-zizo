import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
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


PortfolioDb _seedDb() {
  final db = PortfolioDb.openAt(':memory:');
  db.upsert(Bag(
    id: 'b1',
    assetCode: 'GOLD_21',
    weightGrams: Decimal.parse('50'),
    paidEgpPerGram: Decimal.parse('3000'),
    makingPaidEgp: Decimal.parse('500'),
    boughtAt: DateTime.utc(2026, 10, 1),
    note: 'شبكة',
  ));
  db.upsert(Bag(
    id: 'b2',
    assetCode: 'GOLD_18',
    weightGrams: Decimal.parse('21.5'),
    paidEgpPerGram: Decimal.parse('2100'),
    boughtAt: DateTime.utc(2026, 9, 15),
  ));
  db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
  db.recordSnapshot(Decimal.parse('190000'),
      now: kTestNow.subtract(const Duration(days: 8)));
  db.applySale(
    Sale(
      id: 's1',
      bagId: 'b1',
      assetCode: 'GOLD_21',
      soldGrams: Decimal.parse('10'),
      grossEgp: Decimal.parse('40000'),
      feesEgp: Decimal.parse('500'),
      costBasisEgp: Decimal.parse('30100'),
      realizedProfitEgp: Decimal.parse('9400'),
      soldAt: DateTime.utc(2026, 11, 20),
    ),
    remainingGrams: Decimal.parse('40'),
  );
  return db;
}

Widget _walletApp(PortfolioDb db) => ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: WalletHome())),
      ),
    );


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{'settings.weeklySummary': true});
  setUp(() async => _fonts());

  testWidgets('wallet at 320px / x2 text: no overflow, full page golden', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = _seedDb();

    tester.view.physicalSize = const Size(640, 5200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_walletApp(db));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(WalletHome), matchesGoldenFile('goldens/wallet_x2.png'));
  });

  testWidgets('wallet at 320px/640h / x2 text: drag reaches bottom controls', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final db = _seedDb();

    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_walletApp(db));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('أضف قطعة'), findsNothing);

    final scrollable = find.byType(Scrollable).first;
    var tries = 0;
    while (find.text('أضف قطعة').evaluate().isEmpty && tries < 15) {
      await tester.drag(scrollable, const Offset(0, -280));
      await tester.pumpAndSettle();
      tries++;
    }
    expect(tries, greaterThan(0), reason: 'bottom must not be visible without scrolling');
    expect(find.text('أضف قطعة'), findsOneWidget, reason: 'reached after $tries drags');
    expect(find.textContaining('عمليات البيع'), findsWidgets);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/wallet_x2_scrolled_bottom.png'));

    // تابع السحب حتى نهاية التمرير فعلًا: قسم عمليات البيع يجب أن يظهر كاملًا.
    for (var i = 0; i < 10; i++) {
      await tester.drag(scrollable, const Offset(0, -280));
      await tester.pumpAndSettle();
    }
    final salesHeader = find.textContaining('عمليات البيع');
    expect(salesHeader, findsWidgets);
    final headerBottom = tester.getBottomLeft(salesHeader.first).dy;
    expect(headerBottom, lessThan(640), reason: 'sales section header fully inside viewport at max scroll');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/wallet_x2_scrolled_sales.png'));
  });
}
