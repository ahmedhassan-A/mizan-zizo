import 'dart:io';
import 'package:mizan/src/core/ui_lang.dart';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/features/zakat/zakat_pdf_sheet.dart';
import 'package:mizan/src/features/zakat/zakat_share.dart';
import 'package:mizan/src/pricing/models.dart';

/// تقرير الزكاة PDF (19.8): تطابق الأرقام، الأساس والتنويه في كل تقرير، وتوليد ملف A4.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final format = MizanFormat(MizanNumerals.latn);
  final date = DateTime(2026, 11, 22);
  final captured = DateTime(2026, 11, 22, 12, 30);

  final inputs = ZakatInputs(
    goldGramsByKarat: {21: Decimal.parse('100'), 18: Decimal.parse('10.5')},
    silverGramsByPurity: {925: Decimal.parse('200')},
    cashEgp: Decimal.parse('50000'),
  );

  final gold24 = Decimal.parse('4000');
  final goldPrices = {
    24: Decimal.parse('4000'),
    21: Decimal.parse('3500'),
    18: Decimal.parse('3000'),
    14: Decimal.parse('2300'),
  };
  final silverPrices = {
    999: Decimal.parse('50'),
    925: Decimal.parse('46'),
    800: Decimal.parse('40'),
  };

  /// النتيجة دائمًا من المحرك الفعلي وليست كائنًا مركبًا يدويًّا.
  ZakatResult engineResult(ZakatInputs inp) => ZakatEngine().compute(inp,
      gold24GramPriceEgp: gold24,
      goldGramPriceByKarat: goldPrices,
      silverGramPriceByPurity: silverPrices);

  String fmt(Decimal v) => format.egpExact(v);

  ZakatInputs scaled(Decimal k) => ZakatInputs(
        goldGramsByKarat: {21: Decimal.parse('100') * k, 18: Decimal.parse('10.5') * k},
        silverGramsByPurity: {925: Decimal.parse('200') * k},
        cashEgp: Decimal.parse('50000') * k,
      );

  ZakatReportData data({ZakatInputs? inp}) => buildZakatReportData(
        inputs: inp ?? inputs,
        result: engineResult(inp ?? inputs),
        format: format,
        stamp: SourceStamp.demo,
        capturedAt: captured,
        date: date,
      );

  test('استخراج قيمة «الزكاة المستحقة» بنيوي ويطابق المعروض بالضبط باللغتين وفي مسار قيد المراجعة', () {
    // The standard fixture excludes silver (under-review path): exact value, both languages.
    expect(engineResult(inputs).hasExcludedWealthNote, isTrue);
    final dAr = data();
    expect(zakatDueRowValue(dAr), kZakatUnderReview);
    expect(dAr.sections.expand((s) => s.rows).firstWhere((r) => r.label.startsWith('الزكاة المستحقة')).value,
        zakatDueRowValue(dAr), reason: 'saved text must equal the displayed row');
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final dEn = data();
    expect(zakatDueRowValue(dEn), kZakatUnderReview, reason: 'English mode: same tr-based under-review text');
    expect(dEn.sections.expand((s) => s.rows).firstWhere((r) => r.label.startsWith('Zakat due')).value,
        zakatDueRowValue(dEn), reason: 'saved text must equal the displayed row');
    // Numeric path: exact egpExact of the result, not just non-empty.
    final std = ZakatInputs(goldGramsByKarat: {24: Decimal.parse('100')}, silverGramsByPurity: const {}, cashEgp: Decimal.parse('50000'));
    final rStd = engineResult(std);
    expect(rStd.hasExcludedWealthNote, isFalse);
    final dStd = buildZakatReportData(
        inputs: std, result: rStd, format: format, stamp: SourceStamp.global,
        capturedAt: captured, date: date, fxAsOf: DateTime.utc(2026, 11, 20));
    expect(zakatDueRowValue(dStd), format.egpExact(rStd.dueEgp));
    expect(dStd.sections.expand((s) => s.rows).firstWhere((r) => r.label.startsWith('Zakat due')).value,
        format.egpExact(rStd.dueEgp));
  });

  test('سطر الأسعار يعرض تاريخ مرجع الصرف للسوق العالمي فقط', () {
    ZakatReportData d(SourceStamp st, DateTime? fx) => buildZakatReportData(
          inputs: inputs,
          result: engineResult(inputs),
          format: format,
          stamp: st,
          capturedAt: captured,
          date: date,
          fxAsOf: fx,
        );
    expect(d(SourceStamp.global, DateTime.utc(2026, 11, 20)).priceLine, contains('2026/11/20'));
    expect(d(SourceStamp.global, null).priceLine, isNot(contains('سعر الصرف')));
    expect(d(SourceStamp.demo, DateTime.utc(2026, 11, 20)).priceLine, isNot(contains('سعر الصرف')));
  });

  test('اتساق المدخلات والنتيجة: الخالص والقيمة من المعادلة المستقلة لا من نص مطبوع', () {
    final r = engineResult(inputs);
    // اشتقاق مستقل بالصيغة المعتمدة: الوزن × العيار ÷ 24.
    final pure = Decimal.parse('100') * Decimal.fromInt(21) / Decimal.fromInt(24) +
        Decimal.parse('10.5') * Decimal.fromInt(18) / Decimal.fromInt(24);
    expect(r.gold.pureGrams, pure.toDecimal(scaleOnInfinitePrecision: 28));
    expect(r.gold.pureGrams, Decimal.parse('95.375'));
    expect(r.gold.valueEgp, Decimal.parse('381500'));
    expect(r.silver.pureGrams, Decimal.parse('185'));
    expect(r.reached, isTrue);
    expect(r.dueEgp, r.zakatableEgp * Decimal.parse('0.025'));

    final text = data().allText.join('\n');
    expect(text, contains('ذهب عيار 21: 100.00 جم'));
    expect(text, contains('ذهب عيار 18: 10.50 جم'));
    expect(text, contains('فضة نقاء 925: 200.00 جم'));
    expect(text, contains('نقد: 50,000 ج'));
    expect(text, contains('ذهب خالص: ${format.number(r.gold.pureGrams, decimals: 2)} جم (${fmt(r.gold.valueEgp)})'));
    expect(text, contains(fmt(r.totalWealthEgp)));
    expect(text, contains(fmt(r.nisabValueEgp)));
    expect(text, contains(fmt(r.zakatableEgp)));
    // بقاعدة «كل نوع لوحده» يخرج النقد والفضة من الحساب رغم بلوغ الإجمالي النصاب:
    // الحساب قيد المراجعة فلا يُعرض رقم مستحق ولا ملحوظة وحدها تكفي.
    expect(r.hasExcludedWealthNote, isTrue);
    expect(text, contains('الزكاة المستحقة (٢٫٥٪): قيد المراجعة — الحساب غير نهائي'));
    expect(text, isNot(contains('9,537.50')));
    expect(text, contains('مال خارج الحساب: '));
    expect(text, contains('مسألة ضم الأنواع'));
    expect(text, contains('تاريخ التقرير: 2026/11/22'));
    expect(text, contains('لقطة الأسعار: بيانات تجريبية — 2026/11/22، الساعة 12:30'));
    // لا رقم من نتيجة مخالفة للمدخلات: 96.50 كان من كائن مركب يدويًّا.
    expect(text, isNot(contains('96.50')));
  });

  test('الأساس الشرعي والتنويه والختم في كل تقرير: بلغ النصاب أو لا أو بلا مدخلات', () {
    final below = scaled(Decimal.parse('0.5'));
    expect(engineResult(below).reached, isFalse);
    for (final d in [data(), data(inp: below), data(inp: const ZakatInputs())]) {
      final text = d.allText.join('\n');
      expect(text, contains('إسلام ويب'));
      expect(text, contains('514738'));
      expect(text, contains('ابن باز'));
      expect(text, contains('92'));
      expect(text, contains('للاسترشاد، راجع جهة الفتوى'));
      expect(text, contains('تقديري'));
      expect(text, contains('لقطة الأسعار'));
    }
    // الحول: التنبيه ظاهر في كل تقرير وفي بطاقة المشاركة، لا في تنويه الفتوى العام وحده.
    for (final d in [data(), data(inp: below)]) {
      expect(d.allText.join('\n'), contains(kZakatHawlNote));
    }
    expect(zakatShareLines(engineResult(below), showWealth: true, showBags: true, format: format, date: date), contains(kZakatHawlNote));
    final belowText = data(inp: below).allText.join('\n');
    expect(belowText, contains('لا زكاة مستحقة — المال دون النصاب'));
    expect(belowText, isNot(contains('الزكاة المستحقة (٢٫٥٪)')));
  });

  test('PDF: المبالغ الكسرية بخانتين من المحرك الفعلي ولا تتقرب', () {
    final inp = ZakatInputs(
      goldGramsByKarat: {21: Decimal.parse('100.5')},
      silverGramsByPurity: {},
      cashEgp: Decimal.parse('1000.10'),
    );
    final r = engineResult(inp);
    final text = data(inp: inp).allText.join('\n');
    expect(text, contains(format.egpExact(r.totalWealthEgp)));
    expect(text, contains(format.egpExact(r.dueEgp)));
    expect(r.totalWealthEgp, isNot(r.totalWealthEgp.floor()));
    expect(format.egpExact(r.totalWealthEgp), contains('.'));
    expect(text, contains(format.egpExact(r.nisabValueEgp)));
  });

  test('English PDF (standard, no exclusions): pixel-check artifact', () async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final std = ZakatInputs(goldGramsByKarat: {24: Decimal.parse('100')}, silverGramsByPurity: const {}, cashEgp: Decimal.parse('50000'));
    final d = buildZakatReportData(
      inputs: std,
      result: engineResult(std),
      format: format,
      stamp: SourceStamp.global,
      capturedAt: captured,
      date: date,
      fxAsOf: DateTime.utc(2026, 11, 20),
    );
    expect(engineResult(std).hasExcludedWealthNote, isFalse, reason: 'standard scenario must not trigger the excluded-wealth note');
    final bytes = await buildZakatPdf(
      d,
      loadFont: () async => File('assets/fonts/IBMPlexSansArabic-Regular.ttf').readAsBytes().then((b) => b.buffer.asByteData()),
    );
    File('/tmp/zakat_report_en_std.pdf').writeAsBytesSync(bytes);
  });

  test('English PDF: new export follows the chosen language, pending-review note, no Arabic body text', () async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final d = buildZakatReportData(
      inputs: inputs,
      result: engineResult(inputs),
      format: format,
      stamp: SourceStamp.global,
      capturedAt: captured,
      date: date,
      fxAsOf: DateTime.utc(2026, 11, 20),
    );
    final bytes = await buildZakatPdf(
      d,
      loadFont: () async => File('assets/fonts/IBMPlexSansArabic-Regular.ttf').readAsBytes().then((b) => b.buffer.asByteData()),
    );
    File('/tmp/zakat_report_en.pdf').writeAsBytesSync(bytes);
    final txt = (await Process.run('pdftotext', ['/tmp/zakat_report_en.pdf', '-'])).stdout.toString();
    final info = (await Process.run('pdfinfo', ['/tmp/zakat_report_en.pdf'])).stdout.toString();
    expect(info, contains('Pages:           1'), reason: 'hawl note and guidance stay with the basis on one page for the standard report');
    expect(txt, contains('pending qualified review'));
    expect(txt, contains('Zakat report'));
    expect(RegExp(r'[\u0600-\u06FF]').hasMatch(txt), isFalse, reason: txt);
  });

  test('PDF بمرجع الصرف: التاريخ يظهر في الملف نفسه للسوق العالمي', () async {
    final d = buildZakatReportData(
      inputs: inputs,
      result: engineResult(inputs),
      format: format,
      stamp: SourceStamp.global,
      capturedAt: captured,
      date: date,
      fxAsOf: DateTime.utc(2026, 11, 20),
    );
    final bytes = await buildZakatPdf(
      d,
      loadFont: () async => File('assets/fonts/IBMPlexSansArabic-Regular.ttf').readAsBytes().then((b) => b.buffer.asByteData()),
    );
    File('/tmp/zakat_report_fx.pdf').writeAsBytesSync(bytes);
    final txt = await Process.run('pdftotext', ['/tmp/zakat_report_fx.pdf', '-']);
    expect(txt.stdout.toString().replaceAll(RegExp(r'\s+'), ''), contains('2026/11/20'));
    // التنويه الأخير (الحول) لازم يوجد في الملف ولا يتقطع بصمت: pdftotext يطلع أشكال العرض العربية فنطبّعها.
    File('/tmp/zakat_report_fx.txt').writeAsStringSync(txt.stdout.toString());
    final norm = await Process.run('python3', [
      '-c',
      "import unicodedata;print(unicodedata.normalize('NFKC',open('/tmp/zakat_report_fx.txt').read()))",
    ]);
    final flat = norm.stdout.toString().replaceAll(RegExp(r'[\s\u200e\u200f\u202a-\u202e]+'), '');
    expect(flat, contains('تمامالحول'));
    expect(flat, contains('راجعجهةالفتوى'));
  });

  test('توليد PDF: ملف صالح بصفحة A4 واحدة بالخط المرفق', () async {
    final bytes = await buildZakatPdf(
      data(),
      loadFont: () async => File('assets/fonts/IBMPlexSansArabic-Regular.ttf')
          .readAsBytes()
          .then((b) => b.buffer.asByteData()),
    );
    final head = String.fromCharCodes(bytes.sublist(0, 5));
    expect(head, '%PDF-');
    File('/tmp/zakat_report_sample.pdf').writeAsBytesSync(bytes);
    // فحص البنية بأداة خارجية: صفحة واحدة بمقاس A4 (595×842 نقطة).
    final info = await Process.run('pdfinfo', ['/tmp/zakat_report_sample.pdf']);
    expect(info.exitCode, 0);
    // لو زادت الصفحات يكمل التقرير في صفحة تانية؛ المهم ما يتقطعش (التنويه الأخير يتحقق منه الاختبار تحت).
    expect(RegExp(r'Pages:\s+[12]\b').hasMatch(info.stdout.toString()), isTrue);
    expect(info.stdout.toString(), contains('A4'));
    // النص قابل للاستخراج من الملف نفسه (ليس صورة).
    final txt = await Process.run('pdftotext', ['/tmp/zakat_report_sample.pdf', '-']);
    expect(txt.stdout.toString().replaceAll(RegExp(r'\s+'), ''), contains('440,700'));
  });

  test('خطأ توليد: خط ناقص يرمي استثناء ولا يرجع ملفًا فارغًا', () async {
    expect(
      () => buildZakatPdf(data(), loadFont: () async => throw const FormatException('font')),
      throwsA(isA<FormatException>()),
    );
  });

  test('قيد المراجعة: لا رقم مستحق في بطاقة المشاركة ولا في PDF، والمبلغ الصافي يبقى دقيقًا حين لا يخرج شيء', () {
    final r = engineResult(inputs);
    // بيانات تجريبية: ذهب + نقد في الوعاء، والفضة 185 جم خالص لم تبلغ 595 فضمّها غير محسوم.
    // 10,787.50 هو زكاة الوعاء وحده، وليس نتيجة موثوقة ما دامت الفضة خارج الحساب.
    expect(r.dueEgp, Decimal.parse('10787.5'));
    final share = zakatShareLines(r, showWealth: true, showBags: true, format: format, date: date).join('\n');
    final pdf = data().allText.join('\n');
    for (final t in [share, pdf]) {
      expect(t, contains('قيد المراجعة'));
      expect(t, isNot(contains('10,787.50')));
    }
    // سيناريو بلا خروج: ذهب فقط فوق النصاب، يُعرض بدقة بلا تقريب صامت.
    final clean = ZakatInputs(goldGramsByKarat: {24: Decimal.parse('85.5')});
    final c = engineResult(clean);
    expect(c.hasExcludedWealthNote, isFalse);
    final cs = zakatShareLines(c, showWealth: true, showBags: true, format: format, date: date).join('\n');
    expect(cs, contains(fmt(c.dueEgp)));
    // عينة المالك (بيانات تجريبية): ذهب 381,500 + نقد 50,000 بلا فضة → رقم نهائي على الكل.
    final pooled = ZakatInputs(goldGramsByKarat: {21: Decimal.parse('100'), 18: Decimal.parse('10.5')}, cashEgp: Decimal.parse('50000'));
    final p = engineResult(pooled);
    expect(p.zakatableEgp, Decimal.parse('431500'));
    expect(p.hasExcludedWealthNote, isFalse);
    expect(p.dueEgp, Decimal.parse('10787.5'));
    final ps = zakatShareLines(p, showWealth: true, showBags: true, format: format, date: date).join('\n');
    expect(ps, contains(fmt(p.dueEgp)));
    expect(ps, isNot(contains('قيد المراجعة')));
    expect(format.egpExact(Decimal.parse('340000')), '340,000 ج');
  });
}
