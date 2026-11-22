import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app');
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
    ..addFont(File('/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}

Widget _frame(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('sheet_edit_bag', (tester) async {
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
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12))),
      ],
      child: _frame(const WalletHome()),
    ));
    await tester.pumpAndSettle();

    // ضغطة مطولة على الصف تفتح قائمة الإجراءات، ومنها «عدّل» يفتح نموذج التحرير
    // بتاريخ ثابت (تاريخ الشنطة) — النموذج نفسه للإضافة لكن بلا اعتماد على now().
    await tester.longPress(find.text('ذهب عيار 21').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('عدّل'));
    await tester.pumpAndSettle();

    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sheet_edit_bag.png'));
  });

  testWidgets('sheet_add_alert', (tester) async {
    final db = AlertsDb.openAt(':memory:');
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        alertsDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12))),
      ],
      child: _frame(const AlertsHome()),
    ));
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('تنبيه جديد'));
    await tester.pumpAndSettle();

    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sheet_add_alert.png'));
  });

  testWidgets('sheet_goal', (tester) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12))),
      ],
      child: _frame(const WalletHome()),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حدد هدفك'));
    await tester.pumpAndSettle();

    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sheet_goal.png'));
  });

  testWidgets('sheet_sale', (tester) async {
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
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12))),
      ],
      child: _frame(const WalletHome()),
    ));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('ذهب عيار 21').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('سجّل بيع'));
    await tester.pumpAndSettle();

    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sheet_sale.png'));
  });
}
