import 'dart:convert';
import '../../core/ui_lang.dart';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/format/numfmt.dart';
import '../../engines/zakat_engine.dart';
import '../../pricing/models.dart';

/// الأساس الشرعي المطبوع في كل تقرير (19.8): الأساس ومصدره باسم المرجع.
const kZakatReportBasis =
    'النصاب = 85 جرامًا من الذهب الخالص (عيار 24)، والعيارات تُحسب بخالصها (الوزن × العيار ÷ 24). '
    'الأساس على نصي إسلام ويب (فتويا 514738 و205648). '
    'الخلاف موثق: موقع ابن باز يذكر 92 جرامًا، وورد الرقمان في نصوص ابن عثيمين. '
    'النقد يُضم إلى الذهب في وعاء واحد نصابه قيمة 85 جرام ذهب خالص بسعر اليوم. وفي مصادر منها ابن باز وابن عثيمين وإسلام ويب قول آخر: الأقل من نصابي الذهب والفضة، وهو قول موثق لا تأخذ به الحاسبة.';

/// الحول لا تتحقق منه الحاسبة: يظهر في النتيجة والمشاركة وPDF والسجل المحفوظ.
String get kZakatHawlNote => tr('الحاسبة لا تتحقق من مرور سنة هجرية كاملة (الحول) على المال. الزكاة تجب بعد تمام الحول، فتأكد منه بنفسك.', 'The calculator does not check that a full lunar year (hawl) has passed on the wealth. Zakat is due after the hawl is complete, so check it yourself.');

/// بدل رقم الزكاة حين يكون الحساب جزئيًّا بقاعدة قيد المراجعة.
String get kZakatUnderReview => tr('قيد المراجعة — الحساب غير نهائي', 'Under review - the calculation is not final');

/// تنبيه يظهر حين يخرج جزء من المال من الحساب رغم أن الإجمالي بلغ النصاب.
const kZakatExcludedNote =
    'الذهب والنقد يُضمّان في وعاء واحد نصابه قيمة 85 جرام ذهب خالص. أما الفضة أو الوعاء الذي لم يبلغ نصابه وحده فلا حكم معتمدًا في الحاسبة لضمّه مع غيره، فلم يدخل الحساب المال المذكور. '
    'مسألة ضم الأنواع هنا مفتوحة، فراجع جهة الفتوى.';

/// التنويه الثابت في كل تقرير.
String get kZakatReportDisclaimer => '$kZakatHawlNote للاسترشاد، راجع جهة الفتوى.';

/// تنبيه سجل حُسب بطريقة سابقة: لا يُعاد حسابه ولا يُغيَّر، والحساب الجديد سجل جديد.
const kZakatEarlierMethod = 'حُسب بطريقة سابقة (كان النقد يُستبعد إن لم يبلغ نصابه وحده). السجل محفوظ كما هو، واحسب من جديد للنتيجة بالطريقة الحالية.';

/// ختم «تقديري» الثابت.
const kZakatReportEstimatedStamp = 'تقديري';

class ZakatReportRow {
  const ZakatReportRow(this.label, this.value);
  final String label;
  final String value;
}

class ZakatReportSection {
  const ZakatReportSection(this.title, this.rows);
  final String title;
  final List<ZakatReportRow> rows;
}

/// محتوى التقرير كبيانات صرفة: المعاينة والـPDF يُرسمان من نفس القائمة،
/// والاختبار يقارنها بالنتيجة حرفيًّا (19.8).
class ZakatReportData {
  const ZakatReportData({
    required this.title,
    required this.dateLine,
    required this.sections,
    required this.basis,
    required this.disclaimer,
    required this.estimatedStamp,
    required this.priceLine,
    this.methodVersion = ZakatEngine.methodVersion,
  });

  /// إصدار طريقة الحساب وقت الحفظ. سجل بلا هذا الحقل حُفظ بالإصدار 1 (قبل ضم الذهب والنقد).
  final int methodVersion;

  /// إصدار الطريقة في نص سجل محفوظ دون فك كامل، أو null إن كان تالفًا.
  static int? methodVersionOf(String source) {
    try {
      final m = jsonDecode(source) as Map<String, Object?>;
      final v = m['m'];
      return v is int ? v : 1;
    } catch (_) {
      return null;
    }
  }

  final String title;
  final String dateLine;
  final List<ZakatReportSection> sections;
  final String basis;
  final String disclaimer;
  final String estimatedStamp;
  final String priceLine;

  Map<String, Object?> toJson() => {
        'v': 1,
        'm': methodVersion,
        'title': title,
        'dateLine': dateLine,
        'sections': [
          for (final s in sections)
            {
              'title': s.title,
              'rows': [for (final r in s.rows) [r.label, r.value]],
            }
        ],
        'basis': basis,
        'disclaimer': disclaimer,
        'estimatedStamp': estimatedStamp,
        'priceLine': priceLine,
      };

  String encode() => jsonEncode(toJson());

  /// يرمي FormatException لأي شكل غير مطابق: لا يُرسم سجل مشوّه.
  factory ZakatReportData.decode(String source) {
    try {
      final m = jsonDecode(source) as Map<String, Object?>;
      if (m['v'] != 1) throw const FormatException('إصدار غير مدعوم');
      return ZakatReportData(
        title: m['title'] as String,
        dateLine: m['dateLine'] as String,
        sections: [
          for (final s in (m['sections'] as List))
            ZakatReportSection(
              (s as Map)['title'] as String,
              [for (final r in (s['rows'] as List)) ZakatReportRow((r as List)[0] as String, r[1] as String)],
            )
        ],
        basis: m['basis'] as String,
        disclaimer: m['disclaimer'] as String,
        estimatedStamp: m['estimatedStamp'] as String,
        priceLine: m['priceLine'] as String,
        methodVersion: (m['m'] is int) ? m['m'] as int : 1,
      );
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('سجل غير صالح');
    }
  }

  /// كل النصوص مسطّحة (للفحص الآلي على المحتوى المولّد).
  List<String> get allText => [
        title,
        dateLine,
        for (final s in sections) ...[s.title, for (final r in s.rows) '${r.label}: ${r.value}'],
        basis,
        disclaimer,
        estimatedStamp,
        priceLine,
      ];
}

String _stampLabel(SourceStamp s) => switch (s) {
      SourceStamp.global => 'السوق العالمي',
      SourceStamp.local => 'سوق محلي',
      SourceStamp.demo => 'بيانات تجريبية',
    };

String _fmtDate(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

String _fmtTime(DateTime d) =>
    '${_fmtDate(d)}، الساعة ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// يبني محتوى التقرير من المدخلات والنتيجة ولقطة الأسعار (19.8).
ZakatReportData buildZakatReportData({
  required ZakatInputs inputs,
  required ZakatResult result,
  required MizanFormat format,
  required SourceStamp stamp,
  required DateTime capturedAt,
  required DateTime date,
  DateTime? fxAsOf,
}) {
  final goldRows = [
    for (final k in (inputs.goldGramsByKarat.keys.toList()..sort((a, b) => b.compareTo(a))))
      ZakatReportRow('ذهب عيار $k', '${format.number(inputs.goldGramsByKarat[k]!, decimals: 2)} جم'),
  ];
  final silverRows = [
    for (final f in (inputs.silverGramsByPurity.keys.toList()..sort((a, b) => b.compareTo(a))))
      ZakatReportRow('فضة نقاء $f', '${format.number(inputs.silverGramsByPurity[f]!, decimals: 2)} جم'),
  ];
  final cash = inputs.cashEgp;
  return ZakatReportData(
    title: 'تقرير زكاة المال — ميزان',
    dateLine: 'تاريخ التقرير: ${_fmtDate(date)}',
    sections: [
      ZakatReportSection('المدخلات', [
        ...goldRows,
        ...silverRows,
        if (cash != null) ZakatReportRow('نقد', format.egpExact(cash)),
        if (goldRows.isEmpty && silverRows.isEmpty && cash == null)
          const ZakatReportRow('لا مدخلات', '—'),
      ]),
      ZakatReportSection('الحساب', [
        ZakatReportRow('ذهب خالص', '${format.number(result.gold.pureGrams, decimals: 2)} جم (${format.egpExact(result.gold.valueEgp)})'),
        ZakatReportRow('فضة خالصة', '${format.number(result.silver.pureGrams, decimals: 2)} جم (${format.egpExact(result.silver.valueEgp)})'),
        ZakatReportRow('نقد', format.egpExact(result.cashValueEgp)),
        ZakatReportRow('إجمالي المال', format.egpExact(result.totalWealthEgp)),
        ZakatReportRow('قيمة النصاب', format.egpExact(result.nisabValueEgp)),
        ZakatReportRow('المال الخاضع للزكاة', format.egpExact(result.zakatableEgp)),
        ZakatReportRow(
            result.reached ? 'الزكاة المستحقة (٢٫٥٪)' : 'الزكاة المستحقة',
            result.hasExcludedWealthNote
                ? kZakatUnderReview
                : (result.reached ? format.egpExact(result.dueEgp) : 'لا زكاة مستحقة — المال دون النصاب')),
        if (result.hasExcludedWealthNote)
          ZakatReportRow('مال خارج الحساب', format.egpExact(result.excludedEgp)),
      ]),
      if (result.hasExcludedWealthNote) const ZakatReportSection('تنبيه', [ZakatReportRow(kZakatExcludedNote, '')]),
    ],
    basis: kZakatReportBasis,
    disclaimer: kZakatReportDisclaimer,
    estimatedStamp: kZakatReportEstimatedStamp,
    priceLine: 'لقطة الأسعار: ${_stampLabel(stamp)} — ${_fmtTime(capturedAt)}'
        '${fxAsOf != null && stamp == SourceStamp.global ? ' · سعر الصرف مرجعي يومي بتاريخ ${fxAsOf.year}/${fxAsOf.month.toString().padLeft(2, '0')}/${fxAsOf.day.toString().padLeft(2, '0')}' : ''}',
  );
}

/// يولّد PDF بصفحة A4 بيضاء (ورق) بالخط المرفق في التطبيق، بلا طلب خارجي (19.8).
Future<Uint8List> buildZakatPdf(ZakatReportData data, {Future<ByteData> Function()? loadFont}) async {
  final regular = pw.Font.ttf(await (loadFont ?? () => rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'))());
  final bold = pw.Font.ttf(await (loadFont ?? () => rootBundle.load('assets/fonts/IBMPlexSansArabic-SemiBold.ttf'))());
  const ink = PdfColors.grey900;
  const faint = PdfColors.grey700;
  final doc = pw.Document(title: data.title, author: 'ميزان');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      margin: const pw.EdgeInsets.all(32),
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
      // MultiPage: الزيادة تنتقل لصفحة تانية بدل ما تتقطع بصمت (التنويه والحول لازم يظهروا دايمًا).
      build: (ctx) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(data.title, style: pw.TextStyle(font: bold, fontSize: 20, color: ink)),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: pw.BoxDecoration(border: pw.Border.all(color: faint, width: 0.8)),
                child: pw.Text(data.estimatedStamp, style: pw.TextStyle(font: bold, fontSize: 12, color: faint)),
              ),
            ],
          ),
          pw.SizedBox(height: 6),
          pw.Text(data.dateLine, style: pw.TextStyle(fontSize: 11, color: faint)),
          pw.Divider(color: PdfColors.grey500),
          for (final s in data.sections) ...[
            pw.SizedBox(height: 10),
            pw.Text(s.title, style: pw.TextStyle(font: bold, fontSize: 14, color: ink)),
            pw.SizedBox(height: 4),
            for (final r in s.rows)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Expanded(child: pw.Text(r.label, style: pw.TextStyle(fontSize: 12, color: ink, lineSpacing: 3))),
                    if (r.value.isNotEmpty) pw.SizedBox(width: 12),
                    pw.Text(r.value, style: pw.TextStyle(font: bold, fontSize: 12, color: ink)),
                  ],
                ),
              ),
            pw.Divider(color: PdfColors.grey300),
          ],
          pw.SizedBox(height: 10),
          pw.Text('الأساس الشرعي', style: pw.TextStyle(font: bold, fontSize: 13, color: ink)),
          pw.SizedBox(height: 4),
          pw.Text(data.basis, style: pw.TextStyle(fontSize: 11, color: ink, lineSpacing: 4)),
          pw.SizedBox(height: 8),
          pw.Text(data.priceLine, style: pw.TextStyle(fontSize: 11, color: faint)),
          pw.SizedBox(height: 14),
          pw.Divider(color: PdfColors.grey500),
          pw.Text(data.disclaimer, style: pw.TextStyle(font: bold, fontSize: 12, color: ink)),
      ],
    ),
  );
  return doc.save();
}
