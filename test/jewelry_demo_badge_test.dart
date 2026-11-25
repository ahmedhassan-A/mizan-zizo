import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/jewelry/jewelry_screen.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _fonts() async {
  final loader = FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
    'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

AssetQuote _q(String code) => AssetQuote(
      asset: kAssetByCode[code]!,
      rawEgpPerGram: Decimal.parse('4400'),
      buyEgp: Decimal.parse('4600'),
      sellEgp: Decimal.parse('4350'),
      changePct: Decimal.parse('0.8'),
      isEstimated: true,
      stale: StaleLevel.fresh,
      stamp: SourceStamp.demo,
      capturedAt: DateTime.utc(2026, 11, 25, 10),
    );

PriceBoard _demoBoard() => PriceBoard(
      quotes: {for (final k in kJewelryKarats) 'GOLD_$k': _q('GOLD_$k')},
      capturedAt: DateTime.utc(2026, 11, 25, 10),
      stamp: SourceStamp.demo,
    );

Future<void> _pump(WidgetTester tester, Size px, double scale) async {
  tester.view.physicalSize = px;
  tester.view.devicePixelRatio = 2.0;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(ProviderScope(
    overrides: [priceBoardProvider.overrideWith((ref) async => _demoBoard())],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      home: const Directionality(textDirection: TextDirection.rtl, child: JewelryScreen()),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('شارة «تجريبي» بجوار الإجمالي: 390 عادي + 320 خط ×2 بلا تجاوز', (tester) async {
    await _pump(tester, const Size(780, 1688), 1.0);
    await tester.dragUntilVisible(
      find.text('الإجمالي «لو هتشتري»'), find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('تجريبي '), findsOneWidget);
    await expectLater(find.byType(JewelryScreen), matchesGoldenFile('goldens/jewelry_demo_total.png'));

    await _pump(tester, const Size(640, 1400), 2.0);
    await tester.dragUntilVisible(
      find.text('الإجمالي «لو هتشتري»'), find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('تجريبي '), findsOneWidget);
    await expectLater(find.byType(JewelryScreen), matchesGoldenFile('goldens/jewelry_demo_total_x2.png'));
  });
}
