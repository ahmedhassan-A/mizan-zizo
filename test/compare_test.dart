import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/l10n/strings_ext.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/engines/compare_engine.dart';
import 'package:mizan/src/features/compare/compare_screen.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';

/// مصدر تاريخ تجريبي للاختبار: لقطتان موثوقتان موسومتان demo فقط.
class _FakeHistory implements PriceHistorySource {
  final _rows = <String, DatedPrice>{
    '2026-11-01': DatedPrice(
      date: DateTime.utc(2026, 11, 1),
      priceEgpPerGram: Decimal.parse('3000'),
      stamp: SourceStamp.demo,
      capturedAt: DateTime.utc(2026, 11, 1, 12),
    ),
    '2026-11-20': DatedPrice(
      date: DateTime.utc(2026, 11, 20),
      priceEgpPerGram: Decimal.parse('3300'),
      stamp: SourceStamp.demo,
      capturedAt: DateTime.utc(2026, 11, 20, 12),
    ),
  };

  @override
  Future<List<DatedPrice>> series(String assetCode) async => _rows.values.toList();

  String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async => _rows[_key(date)];

  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async =>
      (DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
}


Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  loader.addFont(File('assets/fonts/IBMPlexSansArabic-Regular.ttf')
      .readAsBytes()
      .then((b) => b.buffer.asByteData()));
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

  group('محرك المقارنة', () {
    test('فرق صاعد: جنيه ونسبة وأثر وزن', () {
      final r = comparePrices(
        startPrice: Decimal.parse('3000'),
        endPrice: Decimal.parse('3300'),
        weightGrams: Decimal.parse('10'),
      );
      expect(r.rose, isTrue);
      expect(r.diffEgp, Decimal.parse('300'));
      expect(r.changePct, Decimal.parse('10'));
      expect(r.weightEffectEgp, Decimal.parse('3000'));
    });

    test('فرق هابط سالب', () {
      final r = comparePrices(
        startPrice: Decimal.parse('3300'),
        endPrice: Decimal.parse('3000'),
      );
      expect(r.rose, isFalse);
      expect(r.diffEgp, Decimal.parse('-300'));
      expect(r.weightEffectEgp, isNull);
    });

    test('سعر بداية صفر: لا نسبة', () {
      final r = comparePrices(startPrice: Decimal.zero, endPrice: Decimal.one);
      expect(r.changePct, isNull);
    });

    test('تغير صفر بسعر بداية غير صفر: فرق صفر ونسبة 0.0% (ليست null)', () {
      final r = comparePrices(startPrice: Decimal.parse('3000'), endPrice: Decimal.parse('3000'));
      expect(r.diffEgp, Decimal.zero);
      expect(r.changePct, Decimal.zero);
      expect(r.changePct, isNotNull); // مختلف عن حالة البداية الصفرية
    });
  });

  Widget wrap(Widget child, {List<Override> overrides = const []}) {
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: child,
      ),
    );
  }

  testWidgets('الحالة المقفلة: وصف + زر إعلان يشرح عدم الربط بصدق بلا مشاهدة مفبركة', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const CompareScreen()));
    await tester.pumpAndSettle();
    expect(find.text('افتحها بمشاهدة إعلان'), findsOneWidget);
    expect(find.textContaining('ماضٍ مش توقع'), findsOneWidget);
    await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_locked.png'));

    await tester.tap(find.text('افتحها بمشاهدة إعلان'));
    await tester.pumpAndSettle();
    expect(find.textContaining('الإعلانات مش متاحة دلوقتي'), findsOneWidget);
    // لا فتح وهمي: الأداة ما زالت مقفلة بعد إغلاق الحوار.
    await tester.tap(find.text('تمام'));
    await tester.pumpAndSettle();
    expect(find.text('قارن'), findsNothing);
  });

  testWidgets('تاريخ بلا لقطة موثوقة يُرفض برسالة واضحة بلا تقريب صامت', (tester) async {
    await tester.pumpWidget(wrap(const CompareScreen(), overrides: [
      compareUnlockProvider.overrideWith((ref) => true),
      priceHistoryProvider.overrideWithValue(_FakeHistory()),
    ]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final state = tester.state(find.byType(CompareScreen)) as dynamic;
    state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 15)); // الثاني بلا لقطة
    await tester.pump();
    await tester.tap(find.text('قارن'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مفيش بيانات للتاريخ'), findsOneWidget);
    expect(find.textContaining('ماضٍ مش توقع'), findsOneWidget);
  });

  testWidgets('نتيجة مكتملة: السعران بختميهما والفرق بسهم واتجاه', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const CompareScreen(), overrides: [
      compareUnlockProvider.overrideWith((ref) => true),
      priceHistoryProvider.overrideWithValue(_FakeHistory()),
    ]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final state = tester.state(find.byType(CompareScreen)) as dynamic;
    state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
    await tester.pump();
    await tester.tap(find.text('قارن'));
    await tester.pumpAndSettle();
    expect(find.textContaining('+300'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    // كل سعر يحمل ختم مصدره (demo هنا).
    expect(find.textContaining('بيانات تجريبية'), findsWidgets);
    // وسم «تقديري» وسطر التنويه: ليست سعر صايغ ولا سعر معاملة.
    expect(find.text('تقديري'), findsOneWidget);
    expect(find.textContaining('مش سعر صايغ ولا سعر معاملة'), findsOneWidget);
    await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_result.png'));
  });

  testWidgets('وزن مكتوب غلط: رسالة خطأ ولا مقارنة (مفيش إهمال صامت للرقم)', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const CompareScreen(), overrides: [
      compareUnlockProvider.overrideWith((ref) => true),
      priceHistoryProvider.overrideWithValue(_FakeHistory()),
    ]));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(CompareScreen)) as dynamic;
    state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '1,5');
    await tester.pump();
    expect(find.textContaining('الكسر بنقطة'), findsOneWidget);
    await tester.tap(find.text('قارن'));
    await tester.pumpAndSettle();
    expect(find.textContaining('+300'), findsNothing, reason: 'no result on a rejected weight');
    await tester.enterText(find.byType(TextField), '2e3');
    await tester.pump();
    expect(find.text('اكتب رقمًا صحيحًا'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '10');
    await tester.pump();
    await tester.tap(find.text('قارن'));
    await tester.pumpAndSettle();
    expect(find.textContaining('+300'), findsOneWidget);
  });

  testWidgets('نتيجة مكتملة عند 320px وخط ×2: القائمة والرقائق والنتيجة بلا تجاوز', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(640, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const CompareScreen(), overrides: [
      compareUnlockProvider.overrideWith((ref) => true),
      priceHistoryProvider.overrideWithValue(_FakeHistory()),
    ]));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    final state = tester.state(find.byType(CompareScreen)) as dynamic;
    state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
    await tester.pump();
    await tester.ensureVisible(find.text('قارن'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قارن'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('+300'), findsOneWidget);
    // قائمة نوع الأصل ورقائق التاريخ مرئية فوق النتيجة بلا كسر.
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/x2_compare_result.png'));

    // اسحب فعليًّا حتى يظهر صف النتيجة (الفرق + تقديري) ثم التقطه: إثبات إصلاح Flexible.
    await tester.dragUntilVisible(
        find.textContaining('+300'), find.byType(Scrollable).first, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(find.text('تقديري'), findsOneWidget);
    await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/x2_compare_result_scrolled.png'));
  });

  testWidgets('نتيجة هابطة: السالب بعلامة − داخل عازل LTR وسهم هابط', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(const CompareScreen(), overrides: [
      compareUnlockProvider.overrideWith((ref) => true),
      priceHistoryProvider.overrideWithValue(_FakeHistory()),
    ]));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(CompareScreen)) as dynamic;
    state.debugSetDates(DateTime.utc(2026, 11, 20), DateTime.utc(2026, 11, 1)); // هابط: 3300 -> 3000
    await tester.pump();
    await tester.tap(find.text('قارن'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('−300'), findsOneWidget);
    expect(find.textContaining('(−9.1%)'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
    // العازل LTR موجود حول كل مقطع موسوم (U+2066/U+2069).
    final t = tester.widget<Text>(find.textContaining('−300'));
    expect(t.data, contains('⁦'));
    expect(t.data, contains('⁩'));
  });

  testWidgets('نتيجة بالإنجليزية الفعلية: الفرق والنسبة مرتبان LTR والوسوم إنجليزية', (tester) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        compareUnlockProvider.overrideWith((ref) => true),
        priceHistoryProvider.overrideWithValue(_FakeHistory()),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: AppStrings.supportedLocales,
        home: const Directionality(textDirection: TextDirection.ltr, child: CompareScreen()),
      ),
    ));
    await tester.pumpAndSettle();
    final state = tester.state(find.byType(CompareScreen)) as dynamic;
    state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
    await tester.pump();
    await tester.tap(find.text('Compare'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('+EGP 300'), findsOneWidget);
    expect(find.textContaining('(+10.0%)'), findsOneWidget);
    expect(find.text('Estimated'), findsOneWidget); // EstimatedTag
    expect(find.text('Demo data'), findsNWidgets(2)); // StampBadge للقطتين، لا عربية متبقية
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_result_en.png'));
  });

  testWidgets('قائمة نوع الأصل المفتوحة: العناصر مقروءة عند 390 و320/×2', (tester) async {
    for (final cfg in [(const Size(780, 1688), 1.0, ''), (const Size(640, 1400), 2.0, '_x2')]) {
      tester.platformDispatcher.textScaleFactorTestValue = cfg.$2;
      tester.view.physicalSize = cfg.$1;
      tester.view.devicePixelRatio = 2.0;
      await tester.pumpWidget(wrap(const CompareScreen(), overrides: [
        compareUnlockProvider.overrideWith((ref) => true),
        priceHistoryProvider.overrideWithValue(_FakeHistory()),
      ]));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // القائمة تُرسم في الـ Overlay خارج CompareScreen: الالتقاط على MaterialApp.
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/compare_menu_open${cfg.$3}.png'));
      // أغلق القائمة قبل الضبط التالي.
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.view.reset();
    }
  });

  group('مهلة الفتح 12 ساعة (19.10أ)', () {
    test('بلا منح: مقفلة. وثوابت النافذة 12 ساعة بالضبط', () {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(compareUnlockProvider), isFalse);
      expect(c.read(compareUnlockEndsAtProvider), isNull);
      expect(kCompareUnlockWindow, const Duration(hours: 12));
    });

    test('انتهاء مستقبلي: مفتوحة. ماضٍ: مقفلة. لحظة الانتهاء نفسها: مقفلة', () {
      final fixed = DateTime(2026, 11, 23, 21, 0);
      mizanClock = () => fixed;
      addTearDown(() => mizanClock = DateTime.now);
      final c = ProviderContainer();
      addTearDown(c.dispose);
      c.read(freshnessClockProvider.notifier).touch();

      c.read(compareUnlockEndsAtProvider.notifier).grantUntil(fixed.add(kCompareUnlockWindow));
      expect(c.read(compareUnlockProvider), isTrue);

      c.read(compareUnlockEndsAtProvider.notifier).grantUntil(fixed.subtract(const Duration(minutes: 1)));
      expect(c.read(compareUnlockProvider), isFalse);

      // الحد بالضبط: الوصول للحظة الانتهاء = قفل (isBefore صارم).
      c.read(compareUnlockEndsAtProvider.notifier).grantUntil(fixed);
      expect(c.read(compareUnlockProvider), isFalse);
    });
  });
}
