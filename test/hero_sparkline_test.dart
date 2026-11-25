import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/l10n/strings_ext.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'support/flutter_paths.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Hist implements PriceHistorySource {
  _Hist(this.n);
  final int n;
  @override
  Future<List<DatedPrice>> series(String assetCode) async => [
        for (var i = 0; i < n; i++)
          DatedPrice(
            date: DateTime(2026, 11, 20 + i),
            priceEgpPerGram: Decimal.parse('${3600 + (i * 37) % 90 - i * 3}'),
            stamp: SourceStamp.global,
            capturedAt: DateTime.utc(2026, 11, 20 + i, 12),
          ),
      ];
  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async => null;
  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async => null;
}

Widget _app(int n, Locale loc) => ProviderScope(
      overrides: [
        spotProviderProvider.overrideWithValue(MockProvider()),
        priceHistoryProvider.overrideWithValue(_Hist(n)),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: loc,
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
        home: const Scaffold(body: HomeScreen()),
      ),
    );

Future<void> _fonts() async {
  final l = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['Regular', 'Medium', 'SemiBold']) {
    l.addFont(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await l.load();
  final m = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await m.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _fonts();
  });
  tearDown(() => UiLang.english = false);
  for (final n in [0, 1]) {
    testWidgets('$n لقطة: لا رسم ولا نص تاريخ مختلق', (t) async {
      await t.pumpWidget(_app(n, const Locale('ar')));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(HeroSparkline), findsNothing);
      expect(find.textContaining('من أول تشغيل'), findsNothing);
    });
  }
  testWidgets('3 لقطات: رسم + نص صادق بعدد الأيام، AR', (t) async {
    await t.pumpWidget(_app(3, const Locale('ar')));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(HeroSparkline), findsOneWidget);
    expect(find.textContaining('من أول تشغيل على جهازك · 3 أيام'), findsOneWidget);
  });
  testWidgets('3 لقطات: EN', (t) async {
    UiLang.english = true;
    await t.pumpWidget(_app(3, const Locale('en')));
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Since first launch on this device · 3 days'), findsOneWidget);
  });
  for (final en in [false, true]) {
    testWidgets('لقطة بصرية للبطل مع رسم ${en ? 'EN' : 'AR'}', (t) async {
      UiLang.english = en;
      t.view.physicalSize = const Size(780, 1200);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(6, Locale(en ? 'en' : 'ar')));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/hero_sparkline_${en ? 'en' : 'ar'}.png'));
    });
  }
}
