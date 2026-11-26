import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';

import 'package:mizan/src/features/home/home_portfolio_card.dart';
import 'package:mizan/l10n/app_localizations.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/features/home/ingot_illustration.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/flutter_paths.dart';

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
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

Widget _app(PortfolioDb db) => ProviderScope(
      overrides: [
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: HomeScreen())),
      ),
    );

class _GlobalProvider implements SpotProvider {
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

PortfolioDb _dbWithBag() {
  final db = PortfolioDb.openAt(':memory:');
  db.upsert(Bag(
    id: 'art1',
    assetCode: 'GOLD_21',
    weightGrams: Decimal.parse('10'),
    paidEgpPerGram: Decimal.parse('3000'),
    boughtAt: DateTime.utc(2026, 10, 1),
  ));
  return db;
}

Widget _appVariant(PortfolioDb db, {required ThemeData theme, required Locale locale, required TextDirection dir}) =>
    ProviderScope(
      overrides: [
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        locale: locale,
        localizationsDelegates: [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: const [Locale('ar'), Locale('en')],
        home: Directionality(textDirection: dir, child: const Scaffold(body: HomeScreen())),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('7.3: الضغط على ختم المصدر في الرئيسية يفتح صفحة الشرح', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(PortfolioDb.openAt(':memory:')));
    await tester.pumpAndSettle();
    expect(find.text('مصدر السعر'), findsNothing);
    await tester.tap(find.byType(StampBadge).first);
    await tester.pumpAndSettle();
    expect(find.text('مصدر السعر'), findsOneWidget);
  });

  testWidgets('بلا قطع: لا تظهر بطاقة المحفظة ولا أي رقم محفظة', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(PortfolioDb.openAt(':memory:')));
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('محفظتك'), findsNothing);
  });

  testWidgets('7.3: الأصول المختارة في بطاقة واحدة بفواصل رفيعة بدل بطاقات متطابقة تنافس البطل', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(PortfolioDb.openAt(':memory:')));
    await tester.pumpAndSettle();
    final card24 = find.ancestor(of: find.text('ذهب عيار 24'), matching: find.byKey(const ValueKey('home-assets-panel'))).first;
    final cardUsd = find.ancestor(of: find.text('دولار أمريكي'), matching: find.byKey(const ValueKey('home-assets-panel'))).first;
    expect(tester.widget(card24), same(tester.widget(cardUsd)), reason: 'كل الأصول المختارة في بطاقة واحدة');
    expect(find.descendant(of: card24, matching: find.byType(Divider)), findsNWidgets(4),
        reason: 'أربعة فواصل رفيعة بين خمسة صفوف');
    expect(find.text('ذهب عيار 18'), findsOneWidget);
    expect(find.text('جنيه الذهب'), findsOneWidget);
    expect(find.text('فضة 999'), findsOneWidget);
  });

  testWidgets('بقطع مسجلة: البطاقة تعرض الإجمالي التقديري من قطع المستخدم وبسعر البيع', (tester) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('10'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app(db));
    await tester.pumpAndSettle();
    expect(find.byType(HomePortfolioCard), findsOneWidget);
    expect(find.text('محفظتك'), findsOneWidget);
    expect(find.text('تقديري'), findsWidgets);
    expect(find.text('بيانات تجريبية'), findsWidgets, reason: 'الأساس يُذكر؛ الاختبار بمزود تجريبي');
    expect(find.bySemanticsLabel(RegExp('^محفظتك، القيمة التقديرية')), findsOneWidget);
    final size = tester.getSize(find.byType(HomePortfolioCard));
    expect(size.height, greaterThanOrEqualTo(48));
    for (final l in ['أضف ذهب', 'تنبيه', 'الزكاة', 'قارن']) {
      final r = tester.getRect(find.bySemanticsLabel(l));
      expect(r.width, greaterThanOrEqualTo(48), reason: l);
      expect(r.height, greaterThanOrEqualTo(48), reason: l);
    }
    await expectLater(find.byType(HomeScreen), matchesGoldenFile('goldens/home_portfolio.png'));
    handle.dispose();
  });

  testWidgets('كل القطع بلا سعر صالح: البطاقة تبقى ظاهرة بإفصاح وبلا رقم إجمالي', (tester) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'b9',
      assetCode: 'SILVER_800',
      weightGrams: Decimal.parse('5'),
      paidEgpPerGram: Decimal.parse('1'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    // لوحة فيها عيار 21 فقط: قطعة الفضة 800 بلا سعر صالح.
    await tester.pumpWidget(ProviderScope(
      overrides: [
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Consumer(builder: (c, ref, _) {
              final b = ref.watch(priceBoardProvider).value;
              if (b == null) return const SizedBox();
              return HomePortfolioCard(
                  board: PriceBoard(
                      quotes: {'GOLD_21': b['GOLD_21']!}, capturedAt: b.capturedAt, stamp: b.stamp));
            }),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(HomePortfolioCard), findsOneWidget);
    expect(find.text('محفظتك'), findsOneWidget);
    expect(find.textContaining('مفيش سعر صالح'), findsOneWidget);
    expect(find.text('عدد القطع: 1'), findsOneWidget);
  });

  testWidgets('ختم عالمي: الأساس يُذكر «مش عرض صايغ» ولا يوحي بسعر محلي', (tester) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('10'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(_GlobalProvider()),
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
    await tester.pumpAndSettle();
    expect(find.text('مبني على السعر العالمي المشتق، مش عرض صايغ'), findsOneWidget);
    expect(find.text('بيانات تجريبية'), findsNothing);
  });

  testWidgets('علامة السبائك: تظهر عند مقياس خط ×1.3 وتختفي فوقه', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await tester.pumpWidget(_app(_dbWithBag()));
    await tester.pumpAndSettle();
    expect(find.byType(HomePortfolioCard), findsOneWidget);
    expect(find.byType(MizanIngotMark), findsOneWidget, reason: 'الحد ×1.3 يبقي الزخرفة');

    tester.platformDispatcher.textScaleFactorTestValue = 1.31;
    await tester.pumpWidget(_app(_dbWithBag()));
    await tester.pumpAndSettle();
    expect(find.byType(HomePortfolioCard), findsOneWidget);
    expect(find.byType(MizanIngotMark), findsNothing, reason: 'فوق ×1.3 تُسقَط الزخرفة لصالح النص');
  });

  testWidgets('ضيق 320 بمقياس ×1.3: الزخرفة بلا فيض ولا تداخل مع النص', (tester) async {
    tester.view.physicalSize = const Size(640, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    await tester.pumpWidget(_app(_dbWithBag()));
    await tester.pumpAndSettle();
    expect(find.byType(HomePortfolioCard), findsOneWidget);
    expect(find.byType(MizanIngotMark), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'لا فيض عند 320×1.3');
    final art = tester.getRect(find.byType(MizanIngotMark));
    final value = tester.getRect(find.byType(HomePortfolioCard));
    expect(art.left, greaterThanOrEqualTo(value.left), reason: 'الزخرفة داخل حدود البطاقة');
    expect(art.right, lessThanOrEqualTo(value.right), reason: 'الزخرفة داخل حدود البطاقة');
    await expectLater(find.byType(HomePortfolioCard), matchesGoldenFile('goldens/home_portfolio_card_320_x13.png'));
  });

  testWidgets('البطاقة بالوضع الفاتح: العلامة والأرقام مقروءة', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_appVariant(_dbWithBag(),
        theme: MizanTheme.light(), locale: const Locale('ar'), dir: TextDirection.rtl));
    await tester.pumpAndSettle();
    expect(find.byType(HomePortfolioCard), findsOneWidget);
    expect(find.byType(MizanIngotMark), findsOneWidget);
    await expectLater(find.byType(HomePortfolioCard), matchesGoldenFile('goldens/home_portfolio_card_light.png'));
  });

  testWidgets('البطاقة en LTR: العلامة في الطرف الصحيح والنص بلا قطع', (tester) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    await tester.pumpWidget(_appVariant(_dbWithBag(),
        theme: MizanTheme.dark(), locale: const Locale('en'), dir: TextDirection.ltr));
    await tester.pumpAndSettle();
    expect(find.byType(HomePortfolioCard), findsOneWidget);
    expect(find.byType(MizanIngotMark), findsOneWidget);
    expect(tester.takeException(), isNull, reason: 'لا فيض تخطيط في LTR');
    final card = tester.getRect(find.byType(HomePortfolioCard));
    final art = tester.getRect(find.byType(MizanIngotMark));
    expect(art.center.dx, greaterThan(card.center.dx), reason: 'LTR: الزخرفة على يمين النص');
    await expectLater(find.byType(HomePortfolioCard), matchesGoldenFile('goldens/home_portfolio_card_en.png'));
  });
}
