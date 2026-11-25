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
const _kZakatReportBasisAr =
    'النصاب = 85 جرامًا من الذهب الخالص (عيار 24)، والعيارات تُحسب بخالصها (الوزن × العيار ÷ 24). '  // l10n-ok: canonical Arabic legal original; English twin in kZakatReportBasis getter
    'الأساس على نصي إسلام ويب (فتويا 514738 و205648). '  // l10n-ok: canonical Arabic legal original; English twin in kZakatReportBasis getter
    'الخلاف موثق: موقع ابن باز يذكر 92 جرامًا، وورد الرقمان في نصوص ابن عثيمين. '  // l10n-ok: canonical Arabic legal original; English twin in kZakatReportBasis getter
    'النقد يُضم إلى الذهب في وعاء واحد نصابه قيمة 85 جرام ذهب خالص بسعر اليوم. وفي مصادر منها ابن باز وابن عثيمين وإسلام ويب قول آخر: الأقل من نصابي الذهب والفضة، وهو قول موثق لا تأخذ به الحاسبة.';  // l10n-ok: canonical Arabic legal original; English twin in kZakatReportBasis getter

/// النص العربي الأصلي للحول (المرجع، ثابت مهما كانت لغة الواجهة).
const kZakatHawlNoteAr = 'الحاسبة لا تتحقق من مرور سنة هجرية كاملة (الحول) على المال. الزكاة تجب بعد تمام الحول، فتأكد منه بنفسك.';  // l10n-ok: canonical Arabic hawl note; English twin via kZakatHawlNote getter

/// الحول لا تتحقق منه الحاسبة: يظهر في النتيجة والمشاركة وPDF والسجل المحفوظ.
String get kZakatHawlNote => tr('الحاسبة لا تتحقق من مرور سنة هجرية كاملة (الحول) على المال. الزكاة تجب بعد تمام الحول، فتأكد منه بنفسك.', 'The calculator does not check that a full lunar year (hawl) has passed on the wealth. Zakat is due after the hawl is complete, so check it yourself.');

/// بدل رقم الزكاة حين يكون الحساب جزئيًّا بقاعدة قيد المراجعة.
const kZakatUnderReviewAr = 'قيد المراجعة — الحساب غير نهائي';  // l10n-ok: canonical Arabic half of the under-review constant, paired with kZakatUnderReviewEn for the cross-locale history matcher
const kZakatUnderReviewEn = 'Under review - the calculation is not final';
String get kZakatUnderReview => tr(kZakatUnderReviewAr, kZakatUnderReviewEn);

/// هل النص المحفوظ هو «قيد المراجعة» بأي من اللغتين؟ النص يُخزَّن بلغة وقت الحفظ،
/// ومطابقته بلغة العرض الحالية وحدها كانت تُسقط السجل المعروض بلغة أخرى في فرع
/// «دون النصاب» — تسوية زائفة لحكم ما زال معلَّقًا (مراجعة 126).
bool isZakatUnderReviewText(String dueText) =>
    dueText == kZakatUnderReviewAr || dueText == kZakatUnderReviewEn;
// توافقية دائمة (مراجعة 127): السجلات المحفوظة تحمل نص إحدى هاتين الثابتتين حرفيًّا
// بلغة وقت الحفظ. تغيير أي من النصين يكسر تعرُّف السجل التاريخي على حالته المعلَّقة،
// فعند أي إعادة صياغة مستقبلية يُضاف النص الجديد إلى المطابقة ويُبقى القديم، ولا
// تُعدَّل الثابتتان ولا تُرحَّل النصوص المخزنة.

/// الأساس الشرعي في التقرير: عربي أصلي، وفي الإنجليزية ترجمة مع تنبيه بأنها بانتظار مراجعة مؤهلة.
String get kZakatReportBasis => UiLang.english
    ? 'Nisab = 85 g of pure gold (karat 24); karats count by their pure content (weight x karat / 24). '
        'Basis: two IslamWeb texts (fatwas 514738 and 205648). '
        'A documented difference: the Ibn Baz site gives 92 g, and both figures appear in Ibn Uthaymeen texts. '
        'Cash is added to gold in one pool whose nisab is the value of 85 g pure gold at today\'s price. Other sources, including Ibn Baz, Ibn Uthaymeen and IslamWeb, hold another view: the lower of the gold and silver nisabs. That view is documented and this calculator does not use it. '
        '(English translation pending qualified review.)'
    : _kZakatReportBasisAr;

/// تنبيه يظهر حين يخرج جزء من المال من الحساب رغم أن الإجمالي بلغ النصاب.
const kZakatExcludedNote =
    'الذهب والنقد يُضمّان في وعاء واحد نصابه قيمة 85 جرام ذهب خالص. أما الفضة أو الوعاء الذي لم يبلغ نصابه وحده فلا حكم معتمدًا في الحاسبة لضمّه مع غيره، فلم يدخل الحساب المال المذكور. '  // l10n-ok: canonical Arabic legal original; English twin in kZakatExcludedNoteLocal
    'مسألة ضم الأنواع هنا مفتوحة، فراجع جهة الفتوى.';  // l10n-ok: canonical Arabic legal original; English twin in kZakatExcludedNoteLocal

/// نص التنبيه لتقرير/تصدير بلغة الواجهة (الأصل العربي ثابت أعلاه للشاشة التي تعرضه بجانب ترجمتها).
String get kZakatExcludedNoteLocal => UiLang.english
    ? 'Gold and cash are pooled into one asset base whose nisab is the value of 85 g pure gold. How to combine silver, or an amount below its own nisab, with other wealth has no settled ruling in this calculator, so the amount mentioned was left out of the calculation. This question is open here; consult a fatwa authority. (English translation pending qualified review.)'
    : kZakatExcludedNote;

/// التنويه الثابت في كل تقرير.
String get kZakatReportDisclaimer => tr('$kZakatHawlNote للاسترشاد، راجع جهة الفتوى.', '$kZakatHawlNote For guidance only, ask a fatwa authority.');

/// تنبيه سجل حُسب بطريقة سابقة: لا يُعاد حسابه ولا يُغيَّر، والحساب الجديد سجل جديد.
String get kZakatEarlierMethod => tr('حُسب بطريقة سابقة (كان النقد يُستبعد إن لم يبلغ نصابه وحده). السجل محفوظ كما هو، واحسب من جديد للنتيجة بالطريقة الحالية.', 'Calculated with an earlier method (cash used to be excluded if it did not reach the nisab alone). The record is kept as it is; calculate again for the result with the current method.');

/// ختم «تقديري» الثابت.
String get kZakatReportEstimatedStamp => tr('تقديري', 'Estimate');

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
    this.dueValue = '',
  });

  /// قيمة سطر «الزكاة المستحقة» كما عُرضت وقت البناء (رقم، «قيد المراجعة»، أو «دون النصاب»).
  /// بنيوية من النتيجة وقت التوليد — لا تُستخرج بمطابقة نص مترجم ولا تُخزَّن في reportJson
  /// (toJson بلا تغيير). فارغة في السجلات المفكوكة من التاريخ، وهي لا تحتاجها (إعادة رسم فقط).
  final String dueValue;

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
      if (m['v'] != 1) throw const FormatException('unsupported-version'); // diagnostic only: decode path; callers show generic localized text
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
      throw const FormatException('invalid-record'); // diagnostic only: decode path; callers show generic localized text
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
      SourceStamp.global => tr('السوق العالمي', 'Global market'),
      SourceStamp.local => tr('سوق محلي', 'Local market'),
      SourceStamp.demo => tr('بيانات تجريبية', 'Demo data'),
    };

String _fmtDate(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

String _fmtTime(DateTime d) =>
    tr('${_fmtDate(d)}، الساعة ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}', '${_fmtDate(d)}, ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}');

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
      ZakatReportRow(tr('ذهب عيار $k', 'Gold karat $k'), tr('${format.number(inputs.goldGramsByKarat[k]!, decimals: 2)} جم', '${format.number(inputs.goldGramsByKarat[k]!, decimals: 2)} g')),
  ];
  final silverRows = [
    for (final f in (inputs.silverGramsByPurity.keys.toList()..sort((a, b) => b.compareTo(a))))
      ZakatReportRow(tr('فضة نقاء $f', 'Silver purity $f'), tr('${format.number(inputs.silverGramsByPurity[f]!, decimals: 2)} جم', '${format.number(inputs.silverGramsByPurity[f]!, decimals: 2)} g')),
  ];
  final cash = inputs.cashEgp;
  // قيمة «الزكاة المستحقة» تُحسب مرة هنا وتُستخدم في سطر التقرير وفي dueValue البنيوية.
  final dueValue = result.hasExcludedWealthNote
      ? kZakatUnderReview
      : (result.reached ? format.egpExact(result.dueEgp) : tr('لا زكاة مستحقة — المال دون النصاب', 'No zakat due - wealth is below the nisab'));
  return ZakatReportData(
    title: tr('تقرير زكاة المال — ميزان', 'Zakat report - Mizan'),
    dateLine: tr('تاريخ التقرير: ${_fmtDate(date)}', 'Report date: ${_fmtDate(date)}'),
    sections: [
      ZakatReportSection(tr('المدخلات', 'Inputs'), [
        ...goldRows,
        ...silverRows,
        if (cash != null) ZakatReportRow(tr('نقد', 'Cash'), format.egpExact(cash)),
        if (goldRows.isEmpty && silverRows.isEmpty && cash == null)
          ZakatReportRow(tr('لا مدخلات', 'No inputs'), '—'),
      ]),
      ZakatReportSection(tr('الحساب', 'Calculation'), [
        ZakatReportRow(tr('ذهب خالص', 'Pure gold'), tr('${format.number(result.gold.pureGrams, decimals: 2)} جم (${format.egpExact(result.gold.valueEgp)})', '${format.number(result.gold.pureGrams, decimals: 2)} g (${format.egpExact(result.gold.valueEgp)})')),
        ZakatReportRow(tr('فضة خالصة', 'Pure silver'), tr('${format.number(result.silver.pureGrams, decimals: 2)} جم (${format.egpExact(result.silver.valueEgp)})', '${format.number(result.silver.pureGrams, decimals: 2)} g (${format.egpExact(result.silver.valueEgp)})')),
        ZakatReportRow(tr('نقد', 'Cash'), format.egpExact(result.cashValueEgp)),
        ZakatReportRow(tr('إجمالي المال', 'Total wealth'), format.egpExact(result.totalWealthEgp)),
        ZakatReportRow(tr('قيمة النصاب', 'Nisab value'), format.egpExact(result.nisabValueEgp)),
        ZakatReportRow(tr('المال الخاضع للزكاة', 'Zakatable wealth'), format.egpExact(result.zakatableEgp)),
        ZakatReportRow(
            result.reached ? tr('الزكاة المستحقة (٢٫٥٪)', 'Zakat due (2.5%)') : tr('الزكاة المستحقة', 'Zakat due'),
            dueValue),
        if (result.hasExcludedWealthNote)
          ZakatReportRow(tr('مال خارج الحساب', 'Wealth left out of the calculation'), format.egpExact(result.excludedEgp)),
      ]),
      if (result.hasExcludedWealthNote) ZakatReportSection(tr('تنبيه', 'Note'), [ZakatReportRow(kZakatExcludedNoteLocal, '')]),
    ],
    dueValue: dueValue,
    basis: kZakatReportBasis,
    disclaimer: kZakatReportDisclaimer,
    estimatedStamp: kZakatReportEstimatedStamp,
    priceLine: tr('لقطة الأسعار: ${_stampLabel(stamp)} — ${_fmtTime(capturedAt)}', 'Price snapshot: ${_stampLabel(stamp)} - ${_fmtTime(capturedAt)}') +
        '${fxAsOf != null && stamp == SourceStamp.global ? tr(' · سعر الصرف مرجعي يومي بتاريخ ${fxAsOf.year}/${fxAsOf.month.toString().padLeft(2, '0')}/${fxAsOf.day.toString().padLeft(2, '0')}', ' · daily reference exchange rate dated ${fxAsOf.year}/${fxAsOf.month.toString().padLeft(2, '0')}/${fxAsOf.day.toString().padLeft(2, '0')}') : ''}',
  );
}

/// يولّد PDF بصفحة A4 بيضاء (ورق) بالخط المرفق في التطبيق، بلا طلب خارجي (19.8).
Future<Uint8List> buildZakatPdf(ZakatReportData data, {Future<ByteData> Function()? loadFont}) async {
  final regular = pw.Font.ttf(await (loadFont ?? () => rootBundle.load('assets/fonts/IBMPlexSansArabic-Regular.ttf'))());
  final bold = pw.Font.ttf(await (loadFont ?? () => rootBundle.load('assets/fonts/IBMPlexSansArabic-SemiBold.ttf'))());
  const ink = PdfColors.grey900;
  const faint = PdfColors.grey700;
  final doc = pw.Document(title: data.title, author: 'ميزان');  // l10n-ok: app brand name in PDF metadata
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      margin: const pw.EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      textDirection: UiLang.english ? pw.TextDirection.ltr : pw.TextDirection.rtl,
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
                padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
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
          pw.Text(tr('الأساس الشرعي', 'Religious basis'), style: pw.TextStyle(font: bold, fontSize: 13, color: ink)),
          pw.SizedBox(height: 4),
          pw.Text(data.basis, style: pw.TextStyle(fontSize: 11, color: ink, lineSpacing: 4)),
          pw.SizedBox(height: 8),
          pw.Text(data.priceLine, style: pw.TextStyle(fontSize: 11, color: faint)),
          pw.SizedBox(height: 6),
          pw.Divider(color: PdfColors.grey500),
          pw.Text(data.disclaimer, style: pw.TextStyle(font: bold, fontSize: 12, color: ink)),
      ],
    ),
  );
  return doc.save();
}
