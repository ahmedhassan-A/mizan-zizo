import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter/widgets.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('wallet', (tester) async {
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

    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12))),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: WalletHome())),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(WalletHome), matchesGoldenFile('goldens/wallet.png'));
  });
}
