import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'flutter_test_config.dart' show kTestNow;
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/features/prices/price_share.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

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

AssetQuote _q(StaleLevel s, {SourceStamp stamp = SourceStamp.global}) => AssetQuote(
      asset: kAssetByCode['GOLD_21']!,
      rawEgpPerGram: Decimal.parse('4400'),
      buyEgp: Decimal.parse('4600'),
      sellEgp: Decimal.parse('4350'),
      changePct: Decimal.parse('0.8'),
      isEstimated: true,
      stale: s,
      stamp: stamp,
      capturedAt: kTestNow.subtract(switch (s) {
        StaleLevel.fresh => const Duration(minutes: 5),
        StaleLevel.stale => const Duration(minutes: 30),
        StaleLevel.outdated => const Duration(hours: 7),
      }),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async => _fonts());
  final f = MizanFormat(MizanNumerals.latn);

  test('lines: fresh shows sell and buy, outdated shows no numbers', () {
    final fresh = priceShareLines(_q(StaleLevel.fresh), f, kTestNow);
    expect(fresh.any((l) => l.contains('4,350')), isTrue);
    expect(fresh.any((l) => l.contains('4,600')), isTrue);
    final old = priceShareLines(_q(StaleLevel.outdated), f, DateTime.utc(2026, 11, 22, 14, 30));
    expect(old.join(' ').contains(RegExp(r'\d{1,3},\d{3}')), isFalse);
    expect(old.first, contains('قديم'));
  });

  test('provenance text per stamp, never implies a jeweler offer', () {
    expect(priceShareProvenance(SourceStamp.global), contains('مش عرض صائغ'));
    expect(priceShareProvenance(SourceStamp.demo), contains('تجريبية'));
    final l = priceShareLines(_q(StaleLevel.fresh), f, DateTime.utc(2026, 11, 22, 14, 30));
    expect(l.where((x) => x.contains('(تقدير)')).length, 2);
  });

  test('regression: production-style quote marked fresh but with old capturedAt cannot show prices', () {
    final liar = AssetQuote(
      asset: kAssetByCode['GOLD_21']!,
      buyEgp: Decimal.parse('4600'),
      sellEgp: Decimal.parse('4350'),
      isEstimated: true,
      stale: StaleLevel.fresh,
      stamp: SourceStamp.global,
      capturedAt: kTestNow.subtract(const Duration(hours: 8)),
    );
    expect(priceShareStale(liar), StaleLevel.outdated);
    expect(priceShareLines(liar, f, kTestNow).join(' ').contains(RegExp(r'\d{1,3},\d{3}')), isFalse);
  });

  test('fixtures are internally consistent', () {
    for (final l in StaleLevel.values) {
      expect(priceShareStale(_q(l)), l);
    }
  });

  for (final light in [false, true]) {
    for (final lvl in [StaleLevel.fresh, StaleLevel.outdated]) {
      testWidgets('golden price share ${light ? 'light' : 'dark'} ${lvl.name}', (tester) async {
        tester.view.physicalSize = const Size(1080, 1350);
        tester.view.devicePixelRatio = 3.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          home: Scaffold(body: Center(child: PriceShareCard(quote: _q(lvl), format: f, light: light, displayTime: _q(lvl).capturedAt.toUtc()))),
        ));
        await expectLater(find.byType(PriceShareCard),
            matchesGoldenFile('goldens/price_share_${light ? 'light' : 'dark'}_${lvl.name}.png'));
      });
    }
  }
}
