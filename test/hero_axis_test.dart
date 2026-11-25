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
  _Hist(this.offsets, {this.flat = false, this.precise = false});
  final bool precise;
  List<int> offsets; // أيام من 20 نوفمبر
  final bool flat;
  @override
  Future<List<DatedPrice>> series(String assetCode) async => [
        for (final i in offsets)
          DatedPrice(
            date: DateTime(2026, 11, 20 + i),
            priceEgpPerGram: Decimal.parse(precise ? '3657.00${i % 10}' : flat ? '3657' : '${3600 + (i * 37) % 90 - i * 3}'),
            stamp: SourceStamp.global,
            capturedAt: DateTime.utc(2026, 11, 20 + i, 12),
          ),
      ];
  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async => null;
  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async => null;
}

class _Spot implements SpotProvider {
  _Spot(this.stamp);
  final SourceStamp stamp;
  @override
  Future<SpotBundle> fetch() async {
    final m = await MockProvider().fetch();
    return SpotBundle(xauUsd: m.xauUsd, xagUsd: m.xagUsd, usdEgp: m.usdEgp, fxToEgp: m.fxToEgp, capturedAt: m.capturedAt, stamp: stamp, fxAsOf: m.capturedAt);
  }
}

Widget _app(_Hist h, Locale loc, {SourceStamp stamp = SourceStamp.global, bool light = false}) => ProviderScope(
      overrides: [
        spotProviderProvider.overrideWithValue(_Spot(stamp)),
        priceHistoryProvider.overrideWithValue(h),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: light ? MizanTheme.light() : MizanTheme.dark(),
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

  test('تسميات المحور: القيم الفعلية فقط', () {
    expect(heroAxisLabels([3657, 3657, 3657]), ['3,657']);
    expect(heroAxisLabels([3600.4, 3668.2, 3650]), ['3,668', '3,600']);
    expect(heroAxisLabels([1234567.0, 999.0]), ['1,234,567', '999']);
    expect(heroAxisLabels([3657.2, 3657.4, 3657.3]), ['3,657.4', '3,657.2']);
    expect(heroAxisLabels([3657.001, 3657.004]), ['3,657.004', '3,657.001']);
  });

  final cases = <String, (List<int>, bool, bool, double, bool)>{
    'longlabel_en_dark_x2': ([0, 1, 2, 3], false, false, 2.0, true),
    // اسم: (أيام، ثابت، فاتح، مقياس الخط، إنجليزي)
    'flat_ar_dark_x1': ([0, 1, 2, 3], true, false, 1.0, false),
    'gaps_en_light_x2': ([0, 1, 2, 5, 6, 9], false, true, 2.0, true),
    'crossyear_ar_dark_x1': ([0, 1, 2, 45, 46], false, false, 1.0, false),
    'precise_en_dark_x2': ([0, 1], false, false, 2.0, true),
    'twodays_en_dark_x1': ([0, 1], false, false, 1.0, true),
  };
  for (final e in cases.entries) {
    testWidgets('بطاقة كاملة: ${e.key}', (t) async {
      final (days, flat, light, scale, en) = e.value;
      final name = e.key;
      UiLang.english = en;
      t.view.physicalSize = Size(720, 2800);
      t.view.devicePixelRatio = 2.0;
      t.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(_app(_Hist(days, flat: flat, precise: name.startsWith('longlabel')), Locale(en ? 'en' : 'ar'), light: light));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(noOverflowException(t), isNull);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/hero_axis_${e.key}.png'));
    });
  }
}

Object? noOverflowException(WidgetTester t) => t.takeException();
