import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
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

  ZakatResult result({required bool reached}) => ZakatResult(
        gold: ZakatBagResult(
            pureGrams: Decimal.parse('96.5'),
            nisabGrams: Decimal.parse('85'),
            reached: true,
            valueEgp: Decimal.parse('400000')),
        silver: ZakatBagResult(
            pureGrams: Decimal.parse('185'),
            nisabGrams: Decimal.parse('595'),
            reached: false,
            valueEgp: Decimal.parse('9000')),
        cashValueEgp: Decimal.parse('50000'),
        cashNisabEgp: Decimal.parse('340000'),
        cashReached: false,
        totalWealthEgp: Decimal.parse('459000'),
        zakatableEgp: Decimal.parse('400000'),
        dueEgp: reached ? Decimal.parse('10000') : Decimal.zero,
        reached: reached,
        nisabValueEgp: Decimal.parse('340000'),
      );

  ZakatReportData data({required bool reached, ZakatInputs? inp}) => buildZakatReportData(
        inputs: inp ?? inputs,
        result: result(reached: reached),
        format: format,
        stamp: SourceStamp.demo,
        capturedAt: captured,
        date: date,
      );

  test('أرقام التقرير تطابق النتيجة والمدخلات حرفيًّا', () {
    final text = data(reached: true).allText.join('\n');
    expect(text, contains('ذهب عيار 21: 100.00 جم'));
    expect(text, contains('ذهب عيار 18: 10.50 جم'));
    expect(text, contains('فضة نقاء 925: 200.00 جم'));
    expect(text, contains('نقد: 50,000 ج'));
    expect(text, contains('ذهب خالص: 96.50 جم (400,000 ج)'));
    expect(text, contains('إجمالي المال: 459,000 ج'));
    expect(text, contains('قيمة النصاب: 340,000 ج'));
    expect(text, contains('المال الخاضع للزكاة: 400,000 ج'));
    expect(text, contains('الزكاة المستحقة (٢٫٥٪): 10,000 ج'));
    expect(text, contains('تاريخ التقرير: 2026/11/22'));
    expect(text, contains('لقطة الأسعار: بيانات تجريبية — 2026/11/22 12:30'));
  });

  test('الأساس الشرعي والتنويه والختم في كل تقرير: بلغ النصاب أو لا أو بلا مدخلات', () {
    for (final d in [
      data(reached: true),
      data(reached: false),
      data(reached: false, inp: const ZakatInputs()),
    ]) {
      final text = d.allText.join('\n');
      expect(text, contains('إسلام ويب'));
      expect(text, contains('514738'));
      expect(text, contains('ابن باز'));
      expect(text, contains('92'));
      expect(text, contains('للاسترشاد، راجع جهة الفتوى'));
      expect(text, contains('تقديري'));
      expect(text, contains('لقطة الأسعار'));
    }
    expect(data(reached: false).allText.join('\n'), contains('لا زكاة مستحقة — المال دون النصاب'));
    expect(data(reached: false).allText.join('\n'), isNot(contains('الزكاة المستحقة (٢٫٥٪)')));
  });

  test('توليد PDF: ملف صالح بصفحة A4 واحدة بالخط المرفق', () async {
    final bytes = await buildZakatPdf(
      data(reached: true),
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
    expect(info.stdout.toString(), contains('Pages:           1'));
    expect(info.stdout.toString(), contains('A4'));
    // النص قابل للاستخراج من الملف نفسه (ليس صورة).
    final txt = await Process.run('pdftotext', ['/tmp/zakat_report_sample.pdf', '-']);
    expect(txt.stdout.toString().replaceAll(RegExp(r'\s+'), ''), contains('459,000'));
  });

  test('خطأ توليد: خط ناقص يرمي استثناء ولا يرجع ملفًا فارغًا', () async {
    expect(
      () => buildZakatPdf(data(reached: true), loadFont: () async => throw const FormatException('font')),
      throwsA(isA<FormatException>()),
    );
  });
}
