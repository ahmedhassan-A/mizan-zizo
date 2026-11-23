import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/prices/asset_screen.dart';
import 'package:mizan/src/features/prices/price_share.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flutter_test_config.dart' show kTestNow;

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

Widget _app(String code) => ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider())],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: AssetScreen(code: code)),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('metal page: alert button opens the sheet preset to this asset', (tester) async {
    await tester.pumpWidget(_app('SILVER_999'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اعمل تنبيه'));
    await tester.pumpAndSettle();
    expect(find.text('الأصل'), findsOneWidget);
    expect(find.text('فضة 999'), findsWidgets);
  });

  testWidgets('currency page: no alert button, honest line, share icon present', (tester) async {
    await tester.pumpWidget(_app('USD'));
    await tester.pumpAndSettle();
    expect(find.text('اعمل تنبيه'), findsNothing);
    expect(find.textContaining('والفضة بس'), findsOneWidget);
    expect(find.byTooltip('شارك السعر كصورة'), findsOneWidget);
  });

  test('currency share lines: raw rate only, never buy/sell, own provenance', () {
    final q = AssetQuote(
      asset: kAssetByCode['USD']!,
      rawEgp: Decimal.parse('49.75'),
      isEstimated: false,
      stale: StaleLevel.fresh,
      stamp: SourceStamp.global,
      capturedAt: kTestNow,
    );
    final lines = priceShareLines(q, MizanFormat(MizanNumerals.latn), kTestNow);
    expect(lines.first, contains('49.75'));
    expect(lines.join(' '), isNot(contains('لو هتبيع')));
    expect(priceShareProvenance(q.stamp, currency: true), contains('مش سعر بنك'));
    expect(priceShareHeadline(q), Decimal.parse('49.75'));
  });
}
