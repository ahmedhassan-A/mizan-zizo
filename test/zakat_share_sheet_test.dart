import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/features/zakat/zakat_share.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// معاينة مشاركة الزكاة (19.4) على مستوى الواجهة: الافتراضيات، مفاتيح الإخفاء تغيّر
/// البطاقة المعاينة نفسها، والمحتوى الثابت (الأساس والتنويه ووسم «تقديري») حاضر دائمًا.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  final result = ZakatResult(
    gold: ZakatBagResult(
        pureGrams: Decimal.parse('100'),
        nisabGrams: Decimal.parse('85'),
        reached: true,
        valueEgp: Decimal.parse('400000')),
    silver: ZakatBagResult(
        pureGrams: Decimal.zero, nisabGrams: Decimal.parse('595'), reached: false, valueEgp: Decimal.zero),
    cashValueEgp: Decimal.zero,
    cashNisabEgp: Decimal.parse('340000'),
    cashReached: false,
    totalWealthEgp: Decimal.parse('400000'),
    zakatableEgp: Decimal.parse('400000'),
    dueEgp: Decimal.parse('10000'),
    reached: true,
    nisabValueEgp: Decimal.parse('340000'),
  );

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showZakatShareSheet(
                context,
                result: result,
                stamp: SourceStamp.global,
                capturedAt: DateTime.utc(2026, 11, 22, 12),
                date: DateTime.utc(2026, 11, 22, 15),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
  }

  bool cardHas(WidgetTester tester, String s) => find
      .descendant(of: find.byType(ZakatShareCard), matching: find.textContaining(s))
      .evaluate()
      .isNotEmpty;

  testWidgets('الافتراضي: المال ظاهر والباقات مخفية، والمحتوى الثابت حاضر', (tester) async {
    await open(tester);
    expect(find.text('معاينة البطاقة قبل المشاركة'), findsOneWidget);
    expect(cardHas(tester, 'إجمالي المال'), isTrue);
    expect(cardHas(tester, 'ذهب خالص:'), isFalse);
    expect(cardHas(tester, 'الزكاة المستحقة'), isTrue);
    expect(cardHas(tester, 'النصاب:'), isTrue);
    expect(cardHas(tester, 'للاسترشاد، راجع جهة الفتوى'), isTrue);
    expect(find.descendant(of: find.byType(ZakatShareCard), matching: find.byType(EstimatedTag)), findsOneWidget);
    expect(find.text('شارك البطاقة'), findsOneWidget);
  });

  testWidgets('المفاتيح تغيّر البطاقة المعاينة نفسها', (tester) async {
    await open(tester);
    await tester.tap(find.text('إظهار إجمالي المال'));
    await tester.pumpAndSettle();
    expect(cardHas(tester, 'إجمالي المال'), isFalse);
    await tester.tap(find.text('إظهار تفصيل الباقات'));
    await tester.pumpAndSettle();
    expect(cardHas(tester, 'ذهب خالص:'), isTrue);
    expect(cardHas(tester, 'للاسترشاد، راجع جهة الفتوى'), isTrue);
  });
}
