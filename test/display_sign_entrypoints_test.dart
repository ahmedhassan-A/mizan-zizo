import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/settings.dart';
import 'package:mizan/src/features/wallet/wallet_goals_sales.dart';
import 'package:mizan/src/features/wallet/weekly_summary_card.dart';
import 'package:mizan/src/pricing/provider.dart';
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

/// مداخل العرض الحقيقية (الملخص الأسبوعي وصف البيع) عند أدنى من الدقّة وصفر فعلي وفرق مرئي، بالعربية والإنجليزية.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{'settings.weeklySummary': true});
    await _fonts();
  });
  tearDown(() => UiLang.english = false);
  const owner = 'u:test';

  Future<ProviderContainer> pump(WidgetTester t, PortfolioDb db, Widget body, {Locale locale = const Locale('ar')}) async {
    t.view.physicalSize = const Size(780, 1700);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    late ProviderContainer c;
    await t.pumpWidget(ProviderScope(
      overrides: [
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: Consumer(builder: (ctx, ref, _) {
        c = ProviderScope.containerOf(ctx);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: locale,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('ar'), Locale('en')],
          home: Scaffold(body: SingleChildScrollView(child: body)),
        );
      }),
    ));
    await t.pumpAndSettle();
    return c;
  }

  group('WeeklySummaryCard', () {
    Future<ProviderContainer> weekly(WidgetTester t, String oldTotal, String nowTotal) async {
      final db = PortfolioDb.openAt(':memory:', ownerId: owner);
      addTearDown(db.close);
      db.recordSnapshot(Decimal.parse(oldTotal), now: DateTime.now().toUtc().subtract(const Duration(days: 9)));
      return pump(t, db, WeeklySummaryCard(currentTotal: Decimal.parse(nowTotal), forceShow: true));
    }

    for (final english in [false, true]) {
      final lang = english ? 'EN' : 'AR';
      for (final c in [
        ('+0.4 جنيه أدنى من الدقّة', '100000', '100000.4'),
        ('-0.4 جنيه أدنى من الدقّة', '100000', '99999.6'),
        ('صفر فعلي', '100000', '100000'),
      ]) {
        testWidgets('$lang: ${c.$1} → محايد: بلا + ولا − وسهم مسطّح', (t) async {
          UiLang.english = english;
          await weekly(t, c.$2, c.$3);
          expect(find.byType(WeeklySummaryCard), findsOneWidget);
          expect(find.textContaining('−'), findsNothing);
          expect(find.textContaining('+'), findsNothing);
          expect(find.byIcon(Icons.remove), findsOneWidget);
          expect(find.byIcon(Icons.arrow_upward), findsNothing);
          expect(find.byIcon(Icons.arrow_downward), findsNothing);
        });
      }
      testWidgets('$lang: هبوط مرئي → − وسهم هابط', (t) async {
        UiLang.english = english;
        await weekly(t, '100000', '99000');
        expect(find.textContaining('−'), findsOneWidget);
        expect(find.textContaining('+'), findsNothing);
        expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
      });
      testWidgets('$lang: صعود مرئي → + وسهم صاعد', (t) async {
        UiLang.english = english;
        await weekly(t, '100000', '101000');
        expect(find.textContaining('+'), findsOneWidget);
        expect(find.textContaining('−'), findsNothing);
        expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
      });
    }
  });

  group('SalesSection (_SaleRow)', () {
    Future<(ProviderContainer, PortfolioDb)> sales(WidgetTester t, String profit) async {
      final db = PortfolioDb.openAt(':memory:', ownerId: owner);
      addTearDown(db.close);
      db.upsert(Bag(id: 'b', assetCode: 'GOLD_21', weightGrams: Decimal.parse('8'), paidEgpPerGram: Decimal.parse('3000'), boughtAt: DateTime.utc(2026, 10, 1)));
      db.applySale(
        Sale(
          id: 's',
          bagId: 'b',
          assetCode: 'GOLD_21',
          soldGrams: Decimal.parse('1'),
          grossEgp: Decimal.parse('3500'),
          costBasisEgp: Decimal.parse('3000'),
          realizedProfitEgp: Decimal.parse(profit),
          soldAt: DateTime.utc(2026, 11, 22),
        ),
        remainingGrams: Decimal.parse('7'),
      );
      final c = await pump(t, db, const SalesSection());
      c.invalidate(salesProvider);
      await t.pumpAndSettle();
      await t.tap(find.byType(ExpansionTile));
      await t.pumpAndSettle();
      return (c, db);
    }

    for (final english in [false, true]) {
      final lang = english ? 'EN' : 'AR';
      for (final profit in ['0.4', '-0.4', '0']) {
        testWidgets('$lang: ربح $profit → محايد: بلا إشارة ولون باهت', (t) async {
          UiLang.english = english;
          final (c, _) = await sales(t, profit);
          final z = c.read(formatProvider).egp(Decimal.zero);
          expect(find.text(z), findsOneWidget);
          expect(find.text('+$z'), findsNothing);
          expect(find.text('−$z'), findsNothing);
          final p = t.element(find.byType(SalesSection)).palette;
          expect(t.widget<Text>(find.text(z)).style!.color, p.faint);
        });
      }
      testWidgets('$lang: ربح مرئي +500 → + ولون صاعد', (t) async {
        UiLang.english = english;
        final (c, _) = await sales(t, '500');
        final s = '+${c.read(formatProvider).egp(Decimal.parse('500'))}';
        expect(find.text(s), findsOneWidget);
        expect(t.widget<Text>(find.text(s)).style!.color, t.element(find.byType(SalesSection)).palette.up);
      });
      testWidgets('$lang: خسارة مرئية -500 → − ولون هابط', (t) async {
        UiLang.english = english;
        final (c, _) = await sales(t, '-500');
        final s = '−${c.read(formatProvider).egp(Decimal.parse('500'))}';
        expect(find.text(s), findsOneWidget);
        expect(t.widget<Text>(find.text(s)).style!.color, t.element(find.byType(SalesSection)).palette.down);
      });
    }
  });
}
