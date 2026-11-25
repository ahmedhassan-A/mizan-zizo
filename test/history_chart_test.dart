import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/data/local_price_history.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/features/prices/history_chart.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'flutter_test_config.dart' show kTestNow;

DatedPrice _p(int day, String price) => DatedPrice(
      date: DateTime(2026, 11, day),
      priceEgpPerGram: Decimal.parse(price),
      stamp: SourceStamp.global,
      capturedAt: DateTime.utc(2026, 11, day, 12),
    );

class _H extends EmptyPriceHistory {
  const _H(this.rows);
  final List<DatedPrice> rows;
  @override
  Future<List<DatedPrice>> series(String assetCode) async => rows;
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf']) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
}

Widget _app(PriceHistorySource h, {bool supported = true}) => ProviderScope(
      overrides: [priceHistoryProvider.overrideWithValue(h)],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
              body: SingleChildScrollView(
                  child: Padding(padding: const EdgeInsets.all(16), child: HistoryChart(code: 'GOLD_21', supported: supported)))),
        ),
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  test('range filters recorded points only; gaps are not consecutive', () {
    final all = [_p(1, '3000'), _p(2, '3010'), _p(3, '3020'), _p(6, '3100'), _p(7, '3090')];
    final now = DateTime(2026, 11, 7, 10);
    expect(pointsInRange(all, HistoryRange.week, now).length, 5);
    expect(pointsInRange(all, HistoryRange.all, now).length, 5);
    expect(pointsInRange(all, HistoryRange.week, DateTime(2026, 11, 20)).length, 0);
    expect(areConsecutiveDays(DateTime(2026, 11, 2), DateTime(2026, 11, 3)), isTrue);
    expect(areConsecutiveDays(DateTime(2026, 11, 3), DateTime(2026, 11, 6)), isFalse);
    // DST-safe: across the Egyptian end of summer time (late October).
    expect(areConsecutiveDays(DateTime(2026, 10, 29), DateTime(2026, 10, 30)), isTrue);
  });

  test('LocalPriceHistory.series returns recorded days in order, nothing filled', () async {
    final h = LocalPriceHistory.openAt(':memory:', offsetFor: (_) => Duration.zero);
    AssetQuote q(DateTime cap, String price) => AssetQuote(
          asset: kAssetByCode['GOLD_21']!,
          rawEgpPerGram: Decimal.parse(price),
          isEstimated: true,
          stale: StaleLevel.fresh,
          stamp: SourceStamp.global,
          capturedAt: cap,
        );
    for (final (d, price) in [(5, '3050'), (2, '3000'), (4, '3040')]) {
      final cap = DateTime.utc(2026, 11, d, 12);
      h.record(PriceBoard(quotes: {'GOLD_21': q(cap, price)}, capturedAt: cap, stamp: SourceStamp.global), now: cap);
    }
    final s = await h.series('GOLD_21');
    expect(s.map((e) => e.date.day).toList(), [2, 4, 5]);
    expect(await h.series('GOLD_18'), isEmpty);
  });

  testWidgets('chart with a gap (real points only) golden', (tester) async {
    tester.view.physicalSize = const Size(780, 1500);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final all = [for (final (d, v) in [(1, '3000'), (2, '3040'), (3, '3020'), (6, '3100'), (7, '3090')]) _p(d, v)];
    // kTestNow is 2026-11-22; week range would be empty, so choose "all".
    await tester.pumpWidget(_app(_H(all)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الكل'));
    await tester.pumpAndSettle();
    expect(kTestNow.year, 2026);
    expect(find.text('2026/11/07'), findsWidgets); // آخر تاريخ مسجل ظاهر
    expect(find.text('\u20663,090 ج\u2069 للجرام'), findsWidgets); // القيمة معزولة LTR بعلامات U+2066..2069
    expect(find.text('\u20663,100 ج\u2069 للجرام'), findsWidgets); // أعلى سعر على المحور وفي القائمة
    expect(find.text('2026/11/04'), findsNothing); // يوم لم يُسجَّل لا يظهر
    await expectLater(find.byType(HistoryChart), matchesGoldenFile('goldens/history_chart_gap.png'));
  });

  testWidgets('range chips wrap without overflow at 320dp large font', (tester) async {
    tester.view.physicalSize = const Size(640, 1000);
    tester.view.devicePixelRatio = 2.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(() { tester.view.reset(); tester.platformDispatcher.clearTextScaleFactorTestValue(); });
    final all = [for (final (d, v) in [(1, '3000'), (7, '3090')]) _p(d, v)];
    await tester.pumpWidget(_app(_H(all)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/history_chips_x2.png'));
    // سحب حقيقي لإظهار صفوف الأيام المسجلة ثم التقاطها (لا ensureVisible).
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(find.textContaining('للجرام'), findsWidgets);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/history_chips_x2_rows.png'));
  });

  testWidgets('range chips wrap without overflow at 320dp large font (English)', (tester) async {
    UiLang.english = true;
    addTearDown(() { UiLang.english = false; });
    tester.view.physicalSize = const Size(640, 1000);
    tester.view.devicePixelRatio = 2.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(() { tester.view.reset(); tester.platformDispatcher.clearTextScaleFactorTestValue(); });
    final all = [for (final (d, v) in [(1, '3000'), (7, '3090')]) _p(d, v)];
    await tester.pumpWidget(ProviderScope(
      overrides: [priceHistoryProvider.overrideWithValue(_H(all))],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        home: Directionality(
          textDirection: TextDirection.ltr,
          child: Scaffold(
              body: SingleChildScrollView(
                  child: Padding(padding: const EdgeInsets.all(16), child: HistoryChart(code: 'GOLD_21', supported: true)))),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Week'), findsOneWidget);
    expect(find.text('Recorded days (price per gram)'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/history_chips_en_x2.png'));
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -260));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/history_chips_en_x2_rows.png'));
  });

  testWidgets('empty and single-point states are honest, no chart painted', (tester) async {
    await tester.pumpWidget(_app(const _H([])));
    await tester.pumpAndSettle();
    expect(find.textContaining('ولسه مفيش أيام متسجلة'), findsOneWidget);
    await tester.pumpWidget(_app(_H([_p(20, '3000')])));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 يوم بس'), findsOneWidget);
  });

  testWidgets('unsupported asset says so', (tester) async {
    await tester.pumpWidget(_app(const _H([]), supported: false));
    await tester.pumpAndSettle();
    expect(find.textContaining('مفيش سجل أسعار محفوظ'), findsOneWidget);
  });
}
