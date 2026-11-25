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
  _Hist(this.offsets);
  List<int> offsets; // أيام من 20 نوفمبر
  @override
  Future<List<DatedPrice>> series(String assetCode) async => [
        for (final i in offsets)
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

class _Spot implements SpotProvider {
  _Spot(this.stamp);
  final SourceStamp stamp;
  @override
  Future<SpotBundle> fetch() async {
    final m = await MockProvider().fetch();
    return SpotBundle(xauUsd: m.xauUsd, xagUsd: m.xagUsd, usdEgp: m.usdEgp, fxToEgp: m.fxToEgp, capturedAt: m.capturedAt, stamp: stamp, fxAsOf: m.capturedAt);
  }
}

Widget _app(_Hist h, Locale loc, {SourceStamp stamp = SourceStamp.global}) => ProviderScope(
      overrides: [
        spotProviderProvider.overrideWithValue(_Spot(stamp)),
        priceHistoryProvider.overrideWithValue(h),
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
  Future<void> settle(WidgetTester t) async {
    await t.pump(const Duration(milliseconds: 500));
    await t.pump(const Duration(milliseconds: 500));
  }

  for (final o in [<int>[], [0]]) {
    testWidgets('${o.length} لقطة: لا رسم ولا نص تاريخ مختلق', (t) async {
      await t.pumpWidget(_app(_Hist(o), const Locale('ar')));
      await settle(t);
      expect(find.byType(HeroSparkline), findsNothing);
      expect(find.textContaining('الأيام المسجّلة'), findsNothing);
    });
  }
  testWidgets('3 أيام: رسم + عنوان بالمصدر وعدد الأيام المسجّلة، AR', (t) async {
    await t.pumpWidget(_app(_Hist([0, 1, 2]), const Locale('ar')));
    await settle(t);
    expect(find.byType(HeroSparkline), findsOneWidget);
    expect(find.text('سعر جرام عيار 21 العالمي · الأيام المسجّلة على جهازك: 3 أيام'), findsOneWidget);
  });
  testWidgets('EN', (t) async {
    UiLang.english = true;
    await t.pumpWidget(_app(_Hist([0, 1, 2]), const Locale('en')));
    await settle(t);
    expect(find.text('Global 21K per-gram price · 3 saved days on this device'), findsOneWidget);
  });
  testWidgets('فجوة: العدد = الأيام المسجّلة لا المدة (0،1،9 = 3 أيام) والرسم موجود', (t) async {
    await t.pumpWidget(_app(_Hist([0, 1, 9]), const Locale('ar')));
    await settle(t);
    expect(find.text('سعر جرام عيار 21 العالمي · الأيام المسجّلة على جهازك: 3 أيام'), findsOneWidget);
    expect(find.byType(HeroSparkline), findsOneWidget);
  });
  testWidgets('مصدر العنوان غير عالمي (تجريبي): لا رسم', (t) async {
    await t.pumpWidget(_app(_Hist([0, 1, 2]), const Locale('ar'), stamp: SourceStamp.demo));
    await settle(t);
    expect(find.byType(HeroSparkline), findsNothing);
  });
  testWidgets('لقطة جديدة بعد فتح الشاشة: تظهر عند تقييم لوحة جديدة بلا إعادة تشغيل', (t) async {
    final h = _Hist([0]);
    await t.pumpWidget(_app(h, const Locale('ar')));
    await settle(t);
    expect(find.byType(HeroSparkline), findsNothing);
    h.offsets = [0, 1];
    final c = ProviderScope.containerOf(t.element(find.byType(HomeScreen)));
    c.invalidate(priceBoardProvider);
    await settle(t);
    expect(find.byType(HeroSparkline), findsOneWidget);
    expect(find.text('سعر جرام عيار 21 العالمي · الأيام المسجّلة على جهازك: يومان'), findsOneWidget);
  });
  test('قواعد العدد العربي', () {
    UiLang.english = false;
    expect([for (final n in [1, 2, 3, 10, 11, 25]) heroHistoryCaption(n).split('·')[1].trim()],
        ['الأيام المسجّلة على جهازك: يوم واحد', 'الأيام المسجّلة على جهازك: يومان', 'الأيام المسجّلة على جهازك: 3 أيام', 'الأيام المسجّلة على جهازك: 10 أيام', 'الأيام المسجّلة على جهازك: 11 يومًا', 'الأيام المسجّلة على جهازك: 25 يومًا']);
  });
  for (final en in [false, true]) {
    testWidgets('لقطة بصرية للبطل مع رسم ${en ? 'EN' : 'AR'}', (t) async {
      UiLang.english = en;
      t.view.physicalSize = const Size(780, 1200);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(_Hist([0, 1, 2, 3, 6, 7, 8]), Locale(en ? 'en' : 'ar')));
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/hero_sparkline_${en ? 'en' : 'ar'}.png'));
    });
  }
}
