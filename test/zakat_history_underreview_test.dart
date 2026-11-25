import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_history.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// مراجعة 126: السجل المحفوظ بلغة والمعروض بأخرى كان يُسقط «قيد المراجعة» في فرع
/// «دون النصاب» — تسوية زائفة لحكم معلَّق. الحالة المعلَّقة تبقى مميزة عن «دون النصاب»
/// في الاتجاهين (حفظ عربي→عرض إنجليزي والعكس)، بلا ترحيل للنصوص المخزنة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final format = MizanFormat(MizanNumerals.latn);

  ZakatResult underReviewResult() => ZakatEngine().compute(
        ZakatInputs(
            goldGramsByKarat: {24: Decimal.parse('100')},
            silverGramsByPurity: {925: Decimal.parse('200')},
            cashEgp: Decimal.parse('50000')),
        gold24GramPriceEgp: Decimal.parse('4000'),
        goldGramPriceByKarat: {24: Decimal.parse('4000')},
        silverGramPriceByPurity: {925: Decimal.parse('46')},
      );

  ZakatRecord record(String id, {required bool englishSave, required bool reached}) {
    final result = underReviewResult();
    expect(result.hasExcludedWealthNote, isTrue);
    UiLang.english = englishSave;
    final data = buildZakatReportData(
        inputs: ZakatInputs(
            goldGramsByKarat: {24: Decimal.parse('100')},
            silverGramsByPurity: {925: Decimal.parse('200')},
            cashEgp: Decimal.parse('50000')),
        result: result,
        format: format,
        stamp: SourceStamp.global,
        capturedAt: DateTime.utc(2026, 11, 22, 12, 30),
        date: DateTime.utc(2026, 11, 22));
    UiLang.english = false;
    final dueText = data.dueValue;
    expect(dueText, englishSave ? kZakatUnderReviewEn : kZakatUnderReviewAr);
    return ZakatRecord(
        id: id, savedAt: DateTime.utc(2026, 11, 22, 10), dueText: dueText, reached: reached, reportJson: data.encode());
  }

  Future<void> pumpHistory(WidgetTester tester, List<ZakatRecord> records) async {
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [zakatRecordsProvider.overrideWith(() => _FakeRecords(records))],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: Locale(UiLang.english ? 'en' : 'ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        home: const Scaffold(body: ZakatHistorySheet()),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('حفظ عربي ثم عرض إنجليزي: «قيد المراجعة» لا تتحول إلى Below nisab (reached=false)', (tester) async {
    final rec = record('ar', englishSave: false, reached: false);
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    await pumpHistory(tester, [rec]);
    expect(find.textContaining(kZakatUnderReviewAr), findsWidgets,
        reason: 'stored Arabic pending text stays visible (no silent migration)');
    expect(find.textContaining('Below nisab'), findsNothing, reason: 'pending must never settle as below nisab');
    expect(find.textContaining('Zakat due:'), findsNothing);
  });

  testWidgets('حفظ إنجليزي ثم عرض عربي: Under review لا تتحول إلى دون النصاب (reached=false)', (tester) async {
    final rec = record('en', englishSave: true, reached: false);
    UiLang.english = false;
    await pumpHistory(tester, [rec]);
    expect(find.textContaining(kZakatUnderReviewEn), findsWidgets);
    expect(find.textContaining('دون النصاب'), findsNothing, reason: 'pending must never settle as below nisab');
    expect(find.textContaining('الزكاة المستحقة:'), findsNothing);
  });

  testWidgets('reached=true معلَّق: يبقى نص المراجعة في اللغتين بلا بادئة «المستحقة»', (tester) async {
    final rec = record('arT', englishSave: false, reached: true);
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    await pumpHistory(tester, [rec]);
    expect(find.textContaining(kZakatUnderReviewAr), findsWidgets);
    expect(find.textContaining('Zakat due:'), findsNothing);
    expect(find.textContaining('Below nisab'), findsNothing);
  });

  testWidgets('مطابقة الحالتين: isZakatUnderReviewText تقبل النصين الفعليين فقط', (_) async {
    expect(isZakatUnderReviewText(kZakatUnderReviewAr), isTrue);
    expect(isZakatUnderReviewText(kZakatUnderReviewEn), isTrue);
    expect(isZakatUnderReviewText('EGP 11,250'), isFalse);
    expect(isZakatUnderReviewText('Under review'), isFalse, reason: 'no prefix matching - exact stored texts only');
  });
}

class _FakeRecords extends ZakatRecordsController {
  _FakeRecords(this.records);
  final List<ZakatRecord> records;

  @override
  Future<List<ZakatRecord>> build() async => records;
}
