import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/settings.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/features/zakat/zakat_pdf_sheet.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// تراجع حقيقي على مسار حفظ الورقة في الوضع الإنجليزي: مطابقة التسمية المترجمة
/// كانت ترمي StateError فلا يُحفظ السجل إطلاقًا. الآن dueValue بنيوية من النتيجة،
/// وهذا الاختبار يضغط زر الحفظ فعليًا ويتحقق من النص المحفوظ بالضبط.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final format = MizanFormat(MizanNumerals.latn);

  ZakatResult stdResult() => ZakatEngine().compute(
        ZakatInputs(
            goldGramsByKarat: {24: Decimal.parse('100')},
            silverGramsByPurity: const {},
            cashEgp: Decimal.parse('50000')),
        gold24GramPriceEgp: Decimal.parse('4000'),
        goldGramPriceByKarat: {24: Decimal.parse('4000')},
        silverGramPriceByPurity: const {},
      );

  Future<List<ZakatRecord>> openSheetAndSave(WidgetTester tester, ZakatResult result) async {
    final captured = <ZakatRecord>[];
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        formatProvider.overrideWith((ref) => format),
        isSignedInForRecords.overrideWith((ref) => true),
        zakatRecordsProvider.overrideWith(() => _FakeRecords(captured)),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showZakatPdfSheet(
                context,
                inputs: ZakatInputs(
                    goldGramsByKarat: {24: Decimal.parse('100')},
                    silverGramsByPurity: const {},
                    cashEgp: Decimal.parse('50000')),
                result: result,
                stamp: SourceStamp.global,
                capturedAt: DateTime.utc(2026, 11, 22, 12),
                date: DateTime.utc(2026, 11, 22, 15),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Save to the zakat record'), findsOneWidget);
    await tester.ensureVisible(find.text('Save to the zakat record'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save to the zakat record'));
    await tester.pumpAndSettle();
    expect(find.text("The record wasn't saved. Try again."), findsNothing,
        reason: 'sheet must not surface the save-failure fallback');
    return captured;
  }

  testWidgets('الوضع الإنجليزي: زر الحفظ يحفظ نص «المستحق» بالضبط ولا يرمي', (tester) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final result = stdResult();
    expect(result.hasExcludedWealthNote, isFalse);
    final captured = await openSheetAndSave(tester, result);
    expect(captured, hasLength(1), reason: 'the save must land, not throw StateError');
    expect(captured.single.dueText, format.egpExact(result.dueEgp));
    expect(captured.single.reached, result.reached);
    expect(find.text('Saved to the zakat record'), findsOneWidget);
  });

  testWidgets('الوضع الإنجليزي، مسار قيد المراجعة: يُحفظ نص المراجعة لا رقمًا ولا استثناء', (tester) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final result = ZakatEngine().compute(
      ZakatInputs(
          goldGramsByKarat: {24: Decimal.parse('100')},
          silverGramsByPurity: {925: Decimal.parse('200')},
          cashEgp: Decimal.parse('50000')),
      gold24GramPriceEgp: Decimal.parse('4000'),
      goldGramPriceByKarat: {24: Decimal.parse('4000')},
      silverGramPriceByPurity: {925: Decimal.parse('46')},
    );
    expect(result.hasExcludedWealthNote, isTrue);
    final captured = await openSheetAndSave(tester, result);
    expect(captured, hasLength(1));
    expect(captured.single.dueText, kZakatUnderReview);
  });
}

class _FakeRecords extends ZakatRecordsController {
  _FakeRecords(this.captured);
  final List<ZakatRecord> captured;

  @override
  Future<List<ZakatRecord>> build() async => List.of(captured);

  @override
  Future<void> save(ZakatRecord rec) async {
    captured.add(rec);
    state = AsyncData(List.of(captured));
  }
}
