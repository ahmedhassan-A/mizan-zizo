import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_share.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('zakat_share', (tester) async {
    final result = ZakatResult(
      gold: ZakatBagResult(
        pureGrams: Decimal.parse('100'),
        nisabGrams: Decimal.parse('85'),
        reached: true,
        valueEgp: Decimal.parse('417960.50'),
      ),
      silver: ZakatBagResult(
        pureGrams: Decimal.zero,
        nisabGrams: Decimal.parse('595'),
        reached: false,
        valueEgp: Decimal.zero,
      ),
      cashValueEgp: Decimal.zero,
      cashNisabEgp: Decimal.parse('355265.75'),
      cashReached: false,
      totalWealthEgp: Decimal.parse('417960.50'),
      zakatableEgp: Decimal.parse('417960.50'),
      dueEgp: Decimal.parse('10449.0125'),
      reached: true,
      nisabValueEgp: Decimal.parse('355265.75'),
    );

    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showZakatShareSheet(
                    context,
                    result: result,
                    stamp: SourceStamp.global,
                    capturedAt: DateTime.utc(2026, 11, 22, 12, 0),
                    fxAsOf: DateTime.utc(2026, 11, 20),
                    date: DateTime.utc(2026, 11, 22, 15, 0),
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/zakat_share.png'));
  });
}
