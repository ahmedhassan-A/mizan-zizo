import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطة الرئيسية كاملة والرسم البياني المطبَّق ظاهر فيها.
/// البيانات تركيبية بوضوح: 14 يومًا متتاليًا بقيم خطية (3600 + 7*i)،
/// لا تمثل تاريخًا حقيقيًا ولا تُستخدم إلا لإظهار الرسم في اللقطة.
/// العنوان داخل التطبيق يبقى صادقًا: «الأيام المسجّلة على جهازك».
/// المصدر العالمي مفروض لأن الرسم لا يُعرض مع عنوان مصدر آخر (محلي/تجريبي).
class _Hist implements PriceHistorySource {
  @override
  Future<List<DatedPrice>> series(String assetCode) async => [
        for (var i = 0; i < 14; i++)
          DatedPrice(
            date: DateTime(2026, 11, 10 + i),
            priceEgpPerGram: Decimal.parse('${3600 + 7 * i}'),
            stamp: SourceStamp.global,
            capturedAt: DateTime.utc(2026, 11, 10 + i, 12),
          ),
      ];
  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async => null;
  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async => null;
}

class _Spot implements SpotProvider {
  @override
  Future<SpotBundle> fetch() async {
    final m = await MockProvider().fetch();
    return SpotBundle(
      xauUsd: m.xauUsd,
      xagUsd: m.xagUsd,
      usdEgp: m.usdEgp,
      fxToEgp: m.fxToEgp,
      capturedAt: m.capturedAt,
      stamp: SourceStamp.global,
      fxAsOf: m.capturedAt,
    );
  }
}

Future<void> _fonts() async {
  final l = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['Regular', 'Medium', 'SemiBold']) {
    l.addFont(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await l.load();
  final m = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((bytes) => bytes.buffer.asByteData()));
  await m.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _fonts();
  });

  testWidgets('الرئيسية مع الرسم البياني (بيانات تركيبية متتالية)', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        spotProviderProvider.overrideWithValue(_Spot()),
        priceHistoryProvider.overrideWithValue(_Hist()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: HomeScreen())),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(HeroSparkline), findsOneWidget);
    await expectLater(find.byType(HomeScreen), matchesGoldenFile('goldens/home_chart_synthetic.png'));
  });
}
