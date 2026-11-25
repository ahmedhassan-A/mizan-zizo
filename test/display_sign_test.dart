import 'dart:io';
import 'package:flutter/services.dart' as services;
import 'package:flutter/widgets.dart' show Size, Locale;
import 'package:riverpod/misc.dart' show Override;
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/l10n/strings_ext.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/compare/compare_screen.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/flutter_paths.dart';

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf', 'assets/fonts/IBMPlexSansArabic-SemiBold.ttf']) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

class _Hist implements PriceHistorySource {
  _Hist(String a, String b)
      : _rows = {
          '2026-11-01': DatedPrice(date: DateTime.utc(2026, 11, 1), priceEgpPerGram: Decimal.parse(a), stamp: SourceStamp.demo, capturedAt: DateTime.utc(2026, 11, 1, 12)),
          '2026-11-20': DatedPrice(date: DateTime.utc(2026, 11, 20), priceEgpPerGram: Decimal.parse(b), stamp: SourceStamp.demo, capturedAt: DateTime.utc(2026, 11, 20, 12)),
        };
  final Map<String, DatedPrice> _rows;
  String _k(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  @override
  Future<List<DatedPrice>> series(String c) async => _rows.values.toList();
  @override
  Future<DatedPrice?> priceOn(String c, DateTime d) async => _rows[_k(d)];
  @override
  Future<(DateTime, DateTime)?> trustedRange(String c) async => (DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());
  tearDown(() => UiLang.english = false);

  group('displaySign: اتجاه العرض عند دقّة الحقل', () {
    D(String s) => Decimal.parse(s);
    test('أدنى من الدقّة موجبًا وسالبًا وصفرًا فعليًّا = محايد (0 خانات)', () {
      expect(MizanFormat.displaySign(D('0.4'), decimals: 0), 0);
      expect(MizanFormat.displaySign(D('-0.4'), decimals: 0), 0);
      expect(MizanFormat.displaySign(D('0'), decimals: 0), 0);
    });
    test('حد التقريب: ±0.5 يُقرب بعيدًا عن الصفر فيصير اتجاهًا مرئيًّا', () {
      expect(MizanFormat.displaySign(D('0.5'), decimals: 0), 1);
      expect(MizanFormat.displaySign(D('-0.5'), decimals: 0), -1);
    });
    test('خانة واحدة (النسب في المقارنة/الملخص)', () {
      expect(MizanFormat.displaySign(D('-0.04'), decimals: 1), 0);
      expect(MizanFormat.displaySign(D('0.04'), decimals: 1), 0);
      expect(MizanFormat.displaySign(D('-0.05'), decimals: 1), -1);
      expect(MizanFormat.displaySign(D('0.05'), decimals: 1), 1);
    });
    test('خانتان (الشارة)', () {
      expect(MizanFormat.displaySign(D('-0.004'), decimals: 2), 0);
      expect(MizanFormat.displaySign(D('0.004'), decimals: 2), 0);
      expect(MizanFormat.displaySign(D('-0.005'), decimals: 2), -1);
      expect(MizanFormat.displaySign(D('0.005'), decimals: 2), 1);
    });
  });

  Widget host(Widget child, {List<Override> overrides = const []}) => ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: MizanTheme.dark(),
          locale: const Locale('ar'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('ar')],
          home: Scaffold(body: Center(child: child)),
        ),
      );

  group('ChangeBadge', () {
    Future<void> pumpBadge(WidgetTester t, String v) async {
      await t.pumpWidget(host(ChangeBadge(changePct: Decimal.parse(v), format: MizanFormat(MizanNumerals.latn))));
    }

    for (final english in [false, true]) {
      final lang = english ? 'EN' : 'AR';
      testWidgets('$lang: سالب أدنى من الدقّة → محايد بلا إشارة وسهم مسطّح', (t) async {
        UiLang.english = english;
        await pumpBadge(t, '-0.004');
        expect(find.text('0.00%'), findsOneWidget);
        expect(find.textContaining('-'), findsNothing);
        expect(find.byIcon(Icons.remove), findsOneWidget);
        expect(find.byIcon(Icons.arrow_drop_down), findsNothing);
      });
      testWidgets('$lang: موجب أدنى من الدقّة → محايد بلا +', (t) async {
        UiLang.english = english;
        await pumpBadge(t, '0.004');
        expect(find.text('0.00%'), findsOneWidget);
        expect(find.byIcon(Icons.remove), findsOneWidget);
        expect(find.byIcon(Icons.arrow_drop_up), findsNothing);
      });
      testWidgets('$lang: صفر فعلي → محايد', (t) async {
        UiLang.english = english;
        await pumpBadge(t, '0');
        expect(find.text('0.00%'), findsOneWidget);
        expect(find.byIcon(Icons.remove), findsOneWidget);
      });
      testWidgets('$lang: هبوط/صعود مرئي بسهم وإشارة', (t) async {
        UiLang.english = english;
        await pumpBadge(t, '-0.25');
        expect(find.text('-0.25%'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_drop_down), findsOneWidget);
        await pumpBadge(t, '0.25');
        await t.pump();
        expect(find.text('+0.25%'), findsOneWidget);
        expect(find.byIcon(Icons.arrow_drop_up), findsOneWidget);
      });
    }
  });

  group('Compare: نتيجة بفرق أدنى من دقّة العرض', () {
    Future<void> runCompare(WidgetTester t, String a, String b) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(host(const CompareScreen(), overrides: [
        compareUnlockProvider.overrideWith((ref) => true),
        priceHistoryProvider.overrideWithValue(_Hist(a, b)),
      ]));
      await t.pumpAndSettle();
      final state = t.state(find.byType(CompareScreen)) as dynamic;
      state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
      await t.pump();
      await t.tap(find.text(UiLang.english ? 'Compare' : 'قارن'));
      await t.pumpAndSettle();
    }

    for (final english in [false, true]) {
      final lang = english ? 'EN' : 'AR';
      testWidgets('$lang: هبوط -0.4 جنيه → محايد (لا ‏−‏ ولا سهم هابط)', (t) async {
        UiLang.english = english;
        await runCompare(t, '3000', '2999.6');
        expect(find.textContaining('−'), findsNothing);
        expect(find.byIcon(Icons.arrow_downward), findsNothing);
        expect(find.byIcon(Icons.arrow_upward), findsNothing);
        expect(find.byIcon(Icons.remove), findsWidgets);
        if (!english) await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral.png'));
      });
      testWidgets('$lang: صعود +0.4 → محايد (لا + ولا سهم صاعد)', (t) async {
        UiLang.english = english;
        await runCompare(t, '3000', '3000.4');
        expect(find.textContaining('+0'), findsNothing);
        expect(find.byIcon(Icons.arrow_upward), findsNothing);
      });
      testWidgets('$lang: صفر فعلي → محايد', (t) async {
        UiLang.english = english;
        await runCompare(t, '3000', '3000');
        expect(find.textContaining('+0'), findsNothing);
        expect(find.byIcon(Icons.arrow_upward), findsNothing);
        expect(find.byIcon(Icons.arrow_downward), findsNothing);
      });
      testWidgets('$lang: هبوط مرئي -300 يحتفظ بالإشارة والسهم', (t) async {
        UiLang.english = english;
        await runCompare(t, '3300', '3000');
        expect(find.textContaining('−'), findsWidgets);
        expect(find.byIcon(Icons.arrow_downward), findsOneWidget);
      });
    }

    // مضيف إنجليزي حقيقي: نفس مندوبات التوطين الفعلية للتطبيق (AppStrings) ولغة en، بدل المضيف العربي الثابت أعلاه.
    testWidgets('EN real localization host: neutral state composition', (t) async {
      UiLang.english = true;
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [
          compareUnlockProvider.overrideWith((ref) => true),
          priceHistoryProvider.overrideWithValue(_Hist('3000', '2999.6')),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('en'),
          localizationsDelegates: [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: AppStrings.supportedLocales,
          home: const CompareScreen(),
        ),
      ));
      await t.pumpAndSettle();
      final state = t.state(find.byType(CompareScreen)) as dynamic;
      state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
      await t.pump();
      await t.tap(find.text('Compare'));
      await t.pumpAndSettle();
      expect(find.textContaining('−'), findsNothing);
      expect(find.byIcon(Icons.arrow_downward), findsNothing);
      expect(find.byIcon(Icons.remove), findsWidgets);
      await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral_en_realhost.png'));
    });

    // نفس المضيف الإنجليزي الحقيقي لكن بعرض ضيق (320 منطقي) وبمقياس نص 2x: تركيب الحالة المحايدة فعليًّا، لا افتراضًا.
    Future<void> pumpRealHost(WidgetTester t, Size physical, {double textScale = 1.0}) async {
      UiLang.english = true;
      addTearDown(() => UiLang.english = false);
      t.view.physicalSize = physical;
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      if (textScale != 1.0) {
        t.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await t.pumpWidget(ProviderScope(
        overrides: [
          compareUnlockProvider.overrideWith((ref) => true),
          priceHistoryProvider.overrideWithValue(_Hist('3000', '2999.6')),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('en'),
          localizationsDelegates: [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: AppStrings.supportedLocales,
          home: const CompareScreen(),
        ),
      ));
      await t.pumpAndSettle();
      final state = t.state(find.byType(CompareScreen)) as dynamic;
      state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
      await t.pump();
      await t.tap(find.text('Compare'));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.remove), findsWidgets);
    }

    // إثبات وصول فعلي لحقل الوزن: عودة للأعلى بسحب حقيقي ثم إدخال قيمة والتحقق منها.
    Future<void> proveWeightInput(WidgetTester t) async {
      await t.drag(find.byType(Scrollable).first, const Offset(0, 800));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), '21');
      await t.pump();
      expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '21', reason: 'حقل الوزن متاح وقابل للتحرير');
    }

    testWidgets('EN real host, narrow 320 logical: neutral state composition', (t) async {
      await pumpRealHost(t, const Size(640, 1688));
      await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral_en_realhost_narrow.png'));
      await proveWeightInput(t);
    });

    testWidgets('EN real host, 2x text scale: neutral state composition', (t) async {
      await pumpRealHost(t, const Size(780, 1688), textScale: 2.0);
      await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral_en_realhost_2x.png'));
      // صف النتيجة تحت الطية عند 2x: سحب حقيقي لإظهاره ثم التقاطه (التمرير يثبت الوصول، لا ensureVisible).
      await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await t.pumpAndSettle();
      await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral_en_realhost_2x_scrolled.png'));
      await proveWeightInput(t);
    });

    // نفس الإثبات بالمضيف العربي: ضيق و2x مع سحب حقيقي.
    Future<void> runCompareAr(WidgetTester t, Size physical, {double textScale = 1.0}) async {
      UiLang.english = false;
      t.view.physicalSize = physical;
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      if (textScale != 1.0) {
        t.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      }
      await t.pumpWidget(host(const CompareScreen(), overrides: [
        compareUnlockProvider.overrideWith((ref) => true),
        priceHistoryProvider.overrideWithValue(_Hist('3000', '2999.6')),
      ]));
      await t.pumpAndSettle();
      final state = t.state(find.byType(CompareScreen)) as dynamic;
      state.debugSetDates(DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 20));
      await t.pump();
      await t.tap(find.text('قارن'));
      await t.pumpAndSettle();
    }

    testWidgets('AR host, narrow 320 logical: input and result reachable with real scroll', (t) async {
      await runCompareAr(t, const Size(640, 1688));
      await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral_ar_narrow.png'));
      await proveWeightInput(t);
    });

    testWidgets('AR host, 2x text scale: input and result reachable with real scroll', (t) async {
      await runCompareAr(t, const Size(780, 1688), textScale: 2.0);
      await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral_ar_2x.png'));
      await t.drag(find.byType(Scrollable).first, const Offset(0, -500));
      await t.pumpAndSettle();
      await expectLater(find.byType(CompareScreen), matchesGoldenFile('goldens/compare_neutral_ar_2x_scrolled.png'));
      await proveWeightInput(t);
    });
  });
}
