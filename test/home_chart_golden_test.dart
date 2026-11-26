import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطة الرئيسية كاملة والرسم البياني المطبَّق ظاهر فيها.
/// البيانات تركيبية بوضوح: 14 يومًا بقيم غير خطية (منحنى هبوط ثم صعود
/// يعود إلى السعر الحالي) لإظهار تنعيم المنحنى، لا تمثل تاريخًا حقيقيًا
/// ولا تُستخدم إلا لإظهار الرسم في اللقطة. قطعة المحفظة أيضًا تركيبية.
/// العنوان داخل التطبيق يبقى صادقًا: «الأيام المسجّلة على جهازك».
/// المصدر العالمي مفروض لأن الرسم لا يُعرض مع عنوان مصدر آخر (محلي/تجريبي).
class _Hist implements PriceHistorySource {
  static const _curve = [
    3657, 3648, 3632, 3612, 3598, 3590, 3596,
    3610, 3628, 3644, 3655, 3662, 3660, 3657,
  ];

  @override
  Future<List<DatedPrice>> series(String assetCode) async => [
        for (var i = 0; i < _curve.length; i++)
          DatedPrice(
            date: DateTime(2026, 11, 10 + i),
            priceEgpPerGram: Decimal.parse('${_curve[i]}'),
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
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'syn1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('10'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    await tester.pumpWidget(ProviderScope(
      overrides: [
        spotProviderProvider.overrideWithValue(_Spot()),
        priceHistoryProvider.overrideWithValue(_Hist()),
        portfolioDbProvider.overrideWith((ref) async => db),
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
