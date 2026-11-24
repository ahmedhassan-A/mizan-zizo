import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/core/money/money.dart' hide tryDecimal;
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/prices/prices_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';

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

  Widget wrap(Widget child, {ThemeData? theme, double textScale = 1.0}) {
    return ProviderScope(
      overrides: [
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: theme ?? MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
        ),
      ),
    );
  }

  testWidgets('الثيم الفاتح: الرئيسية تُرسم بلا استثناء تجاوز', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const HomeScreen(), theme: MizanTheme.light()));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(HomeScreen), matchesGoldenFile('goldens/home_light.png'));
  });

  testWidgets('عرض ضيق 320 منطقي: قائمة الأسعار بلا تجاوز', (tester) async {
    tester.view.physicalSize = const Size(640, 2200);
    tester.view.devicePixelRatio = 2.0; // 320x1100 منطقي
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const PricesScreen()));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(PricesScreen), matchesGoldenFile('goldens/prices_narrow.png'));
  });

  testWidgets('نص عربي مكبّر 1.3: الرئيسية بلا تجاوز', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const HomeScreen(), textScale: 1.3));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  group('دقة النقود (9.11)', () {
    test('بوابة الإدخال ترفض القيم غير المالية وتقبل العربية-الهندية', () {
      expect(parsePositiveDecimal('abc'), isNull);
      expect(parsePositiveDecimal('-5'), isNull);
      expect(parsePositiveDecimal('1e9'), isNull); // صيغة علمية مرفوضة
      expect(parsePositiveDecimal('1234.56'), Decimal.parse('1234.56'));
      expect(parsePositiveDecimal('١٢٣٤'), Decimal.parse('1234'));
    });

    test('التقريب عند العرض فقط: ثلث لا يفقد دقة داخليًّا', () {
      final third = (Decimal.one / Decimal.fromInt(3)).toDecimal(scaleOnInfinitePrecision: 28);
      final total = third * Decimal.fromInt(3);
      // المجموع الداخلي يقرب من 1 بدقة 28 خانة بلا فقد مبكر.
      expect((total - Decimal.one).abs() < Decimal.parse('0.0000001'), isTrue);
      final f = MizanFormat(MizanNumerals.latn);
      expect(f.number(third, decimals: 2), '0.33');
    });

    test('تنسيق كبير بفواصل آلاف', () {
      final f = MizanFormat(MizanNumerals.latn);
      expect(f.number(Decimal.parse('1234567.89'), decimals: 2), '1,234,567.89');
    });
  });

  group('ترحيل قاعدة البيانات', () {
    test('الإصدار يُسجَّل والبيانات تنجو من إعادة الفتح', () {
      final dbFile = '${Directory.systemTemp.path}/mizan_mig_test.db';
      final f = File(dbFile);
      if (f.existsSync()) f.deleteSync();
      var db = PortfolioDb.openAt(dbFile);
      db.upsert(Bag(
        id: 'mig1',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('10'),
        paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 11, 1),
      ));
      db.close();
      // إعادة فتح: لا فقدان ولا إعادة تهيئة مكسِّرة.
      db = PortfolioDb.openAt(dbFile);
      final bags = db.loadAll();
      expect(bags.length, 1);
      expect(bags.first.id, 'mig1');
      expect(PortfolioDb.kSchemaVersion, greaterThanOrEqualTo(1));
      db.close();
      f.deleteSync();
    });
  });

  testWidgets('لا رسم بياني بأرقام مختلقة في الرئيسية', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const HomeScreen(), theme: MizanTheme.dark()));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(Sparkline), findsNothing);
  });
}
