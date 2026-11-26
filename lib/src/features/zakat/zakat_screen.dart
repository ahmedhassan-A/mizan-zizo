import 'package:decimal/decimal.dart';
import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../core/entry_hint.dart';
import '../../core/money/money.dart';
import '../../data/auth_state.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../engines/zakat_engine.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';
import 'zakat_history.dart';
import 'zakat_pdf.dart' show kZakatExcludedNote, kZakatHawlNote, kZakatHawlNoteAr;
import 'zakat_pdf_sheet.dart';
import 'zakat_share.dart';

/// شاشة الزكاة (7.6): حساب لحظي بلا زر «احسب»، الأساس الشرعي ظاهر دائمًا.
/// الضيف يحسب بلا حفظ (19.1)؛ الحفظ خلف حساب.
class ZakatScreen extends ConsumerStatefulWidget {
  const ZakatScreen({super.key});

  @override
  ConsumerState<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends ConsumerState<ZakatScreen> {
  final _controllers = <String, TextEditingController>{};

  TextEditingController _c(String key) =>
      _controllers.putIfAbsent(key, () => TextEditingController());

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Decimal? _val(String key) => parsePositiveDecimal(_c(key).text);

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(freshBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(backgroundColor: p.bg.withValues(alpha: 0.9), title: Text(tr('حاسبة الزكاة', 'Zakat calculator'))),
      body: board.when(
        loading: () => const SkeletonBlocks(heights: [120, 220, 72]),
        error: (e, _) => Center(child: Text(tr('مقدرناش نحمّل الأسعار دلوقتي.', 'Couldn\'t load prices right now.'), style: TextStyle(color: p.muted))),
        data: (b) {
          final gold24 = b['GOLD_24']?.rawEgpPerGram;
          // غياب الأسعار: لا حساب على أرقام قديمة أو معدومة (7.6 STALE_DATA).
          if (gold24 == null || b['GOLD_24']!.stale == StaleLevel.outdated) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(MizanSpacing.x6),
                child: Text(
                  tr('الأسعار قديمة أو غير متاحة، مش هينفع نحسب على أرقام قديمة', 'Prices are stale or unavailable, so we can\'t calculate on old numbers'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.warn, fontSize: MizanType.s16),
                ),
              ),
            );
          }

          final goldPrices = <int, Decimal>{
            for (final k in kJewelryKarats) k: b['GOLD_$k']!.rawEgpPerGram!
          };
          final silverPrices = <int, Decimal>{
            for (final f in kZakatSilverPurities) f: b['SILVER_$f']!.rawEgpPerGram!
          };

          final blocked = anyEntryError([
            for (final k in kJewelryKarats) _c('g$k').text,
            for (final f in kZakatSilverPurities) _c('s$f').text,
            _c('cash').text,
          ]);
          final inputs = ZakatInputs(
            goldGramsByKarat: {
              for (final k in kJewelryKarats)
                if (_val('g$k') != null) k: _val('g$k')!
            },
            silverGramsByPurity: {
              for (final f in kZakatSilverPurities)
                if (_val('s$f') != null) f: _val('s$f')!
            },
            cashEgp: _val('cash'),
          );
          final result = ZakatEngine().compute(
            inputs,
            gold24GramPriceEgp: gold24,
            goldGramPriceByKarat: goldPrices,
            silverGramPriceByPurity: silverPrices,
          );

          return ListView(
            padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
            children: [
              // بطاقة النتيجة الحية.
              if (blocked)
                MizanCard( margin: const EdgeInsets.all(4),
                  key: const Key('zakat-blocked'),
                  child: Padding(
                    padding: const EdgeInsets.all(MizanSpacing.x4),
                    child: Text(
                      tr('في رقم مش مفهوم في الحقول تحت. صحّحه الأول: الكسر بنقطة (1.5) والفاصلة للآلاف فقط (1,500). مفيش حساب زكاة لحد ما تصحح.',
                          'A number below is not understood. Fix it first: decimals with a dot (1.5), a comma only for thousands (1,500). No zakat is calculated until then.'),
                      style: TextStyle(color: p.warn, fontSize: MizanType.s14, height: 1.5),
                    ),
                  ),
                )
              else
                MizanCard( margin: const EdgeInsets.all(4),
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('إجمالي مالك: ${format.egpExact(result.totalWealthEgp)}', 'Your total wealth: ${format.egpExact(result.totalWealthEgp)}'),
                          style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                      const SizedBox(height: MizanSpacing.x1),
                      Text(tr('النصاب النهارده: ${format.egpExact(result.nisabValueEgp)}', 'Today\'s nisab: ${format.egpExact(result.nisabValueEgp)}'),
                          style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                      const SizedBox(height: MizanSpacing.x2),
                      if (result.hasExcludedWealthNote) ...[
                        Text(
                            tr('ملحوظة: ${format.egpExact(result.excludedEgp)} من مالك مدخلتش الحساب. $kZakatExcludedNote', 'Note: ${format.egpExact(result.excludedEgp)} of your wealth was not included. Gold and cash are pooled into one asset base whose nisab is the value of 85 grams of pure gold. How to combine silver or an amount that is below nisab on its own is an open question in this calculator, so it was left out. Consult a fatwa authority. (Arabic original: $kZakatExcludedNote)'),
                            style: TextStyle(color: p.warn, fontSize: MizanType.s12, height: 1.5)),
                        const SizedBox(height: MizanSpacing.x2),
                      ],
                      if (result.hasExcludedWealthNote)
                        Text(tr('حساب الزكاة قيد المراجعة ومش نهائي — راجع جهة الفتوى', 'The zakat calculation is under review and not final. Consult a fatwa authority.'),
                            style: TextStyle(color: p.warn, fontSize: MizanType.s16, fontWeight: FontWeight.w600))
                      else if (result.reached)
                        Text(tr('مالك بلغ النصاب، زكاتك: ${format.egpExact(result.dueEgp)}', 'Your wealth reached nisab. Your zakat: ${format.egpExact(result.dueEgp)}'),
                            style: TextStyle(
                                color: p.up,
                                fontSize: MizanType.s20,
                                fontWeight: FontWeight.w600))
                      else
                        Text(tr('مالك لسه أقل من النصاب، ومفيش زكاة مستحقة — والصدقة مستحبة', 'Your wealth is still below nisab, so no zakat is due. Voluntary charity is encouraged.'),
                            style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                      const SizedBox(height: MizanSpacing.x2),
                      // الأساس الشرعي ظاهر دائمًا بلا طي (7.6).
                      if (UiLang.english) ...[
                        Text(
                          'English translation pending qualified review. The Arabic original is shown below and is the reference text.',
                          key: const Key('zakat-translation-caveat'),
                          style: TextStyle(color: p.warn, fontSize: MizanType.s12, height: 1.5),
                        ),
                        const SizedBox(height: MizanSpacing.x1),
                        Text(
                          'Nisab = 85 grams of pure gold (24k) at today\'s price; karats count by their pure content (weight x karat / 24). Gold and cash are pooled into one asset base whose nisab is the value of 85 grams of gold. Other sources, including Ibn Baz, Ibn Uthaymeen and IslamWeb, hold another view: the lower of the gold and silver nisabs, which this calculator does not apply. The basis is IslamWeb\'s two fatwas (514738 and 205648). The disagreement is documented: the Ibn Baz site gives 92 grams, and both figures appear in Ibn Uthaymeen\'s texts. The calculator does not verify that a full lunar year (hawl) has passed on the money; zakat is due after the hawl, so check it yourself. For guidance only, consult a fatwa authority.',
                          style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.6),
                        ),
                        const SizedBox(height: MizanSpacing.x1),
                      ],
                      Text(
                        tr('النصاب = 85 جرام ذهب خالص (عيار 24) بحساب سعر النهارده، والعيارات تُحسب بخالصها (الوزن × العيار ÷ 24). الذهب والنقد يتضموا في وعاء واحد نصابه قيمة 85 جرام ذهب. وفي مصادر منها ابن باز وابن عثيمين وإسلام ويب قول تاني: الأقل من نصابي الذهب والفضة، والحاسبة مش بتاخد بيه. الأساس على نصي إسلام ويب (فتويا 514738 و205648). الخلاف موثق: موقع ابن باز يذكر 92 جرامًا، وورد الرقمان في نصوص ابن عثيمين. $kZakatHawlNoteAr للاسترشاد، راجع جهة الفتوى.',
                            'The nisab is 85 grams of pure gold (24k) at today\'s price, and karats count by pure content (weight x karat / 24). Gold and cash share one pool whose nisab is the value of 85 grams of gold. Some sources, including Ibn Baz, Ibn Uthaymeen and IslamWeb, hold a second view: the lower of the gold and silver nisabs, which this calculator does not follow. The basis is the IslamWeb text (fatwas 514738 and 205648). The disagreement is documented: the Ibn Baz site mentions 92 grams, and both numbers appear in Ibn Uthaymeen texts. $kZakatHawlNote For guidance only, ask a fatwa authority.'),
                        style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.6),
                      ),
                      StampBadge(stamp: b.stamp, capturedAt: b.capturedAt, fxAsOf: b.fxAsOf),
                      const SizedBox(height: MizanSpacing.x2),
                      _breakdown(result, format),
                      if (ref.watch(isSignedInForRecords))
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () => showZakatHistory(context),
                            icon: Icon(Icons.history, size: 18, color: p.gold),
                            label: Text(tr('سجل الزكاة', 'Zakat record'), style: TextStyle(color: p.gold)),
                          ),
                        ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: result.totalWealthEgp > Decimal.zero
                            ? TextButton.icon(
                                onPressed: () => showZakatPdfSheet(
                                  context,
                                  inputs: inputs,
                                  result: result,
                                  stamp: b.stamp,
                                  capturedAt: b.capturedAt,
                                  fxAsOf: b.fxAsOf,
                                ),
                                icon: Icon(Icons.picture_as_pdf_outlined, size: 18, color: p.gold),
                                label: Text(tr('اطبع أو حمّل PDF', 'Print or download PDF'), style: TextStyle(color: p.gold)),
                              )
                            : Tooltip(
                                message: tr('احسب الأول', 'Calculate first'),
                                child: TextButton.icon(
                                  onPressed: null,
                                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                                  label: Text(tr('اطبع أو حمّل PDF', 'Print or download PDF')),
                                ),
                              ),
                      ),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: result.totalWealthEgp > Decimal.zero
                            ? TextButton.icon(
                                onPressed: () => showZakatShareSheet(
                                  context,
                                  result: result,
                                  stamp: b.stamp,
                                  capturedAt: b.capturedAt,
                                  fxAsOf: b.fxAsOf,
                                ),
                                icon: Icon(Icons.share_outlined, size: 18, color: p.gold),
                                label: Text(tr('شارك النتيجة', 'Share the result'), style: TextStyle(color: p.gold)),
                              )
                            : Tooltip(
                                message: tr('احسب الأول', 'Calculate first'),
                                child: TextButton.icon(
                                  onPressed: null,
                                  icon: const Icon(Icons.share_outlined, size: 18),
                                  label: Text(tr('شارك النتيجة', 'Share the result')),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: MizanSpacing.x3),
              MizanCard( margin: const EdgeInsets.all(4),
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('الذهب بالجرام', 'Gold in grams'), style: TextStyle(color: p.gold, fontSize: MizanType.s16)),
                      for (final k in kJewelryKarats)
                        _weightField('g$k', tr('عيار $k', 'Karat $k'), goldPrices[k]!, format),
                      Divider(color: p.hairline),
                      Text(tr('الفضة بالجرام', 'Silver in grams'), style: TextStyle(color: p.silver, fontSize: MizanType.s16)),
                      for (final f in kZakatSilverPurities)
                        _weightField('s$f', tr('نقاء $f', 'Purity $f'), silverPrices[f]!, format),
                      Divider(color: p.hairline),
                      _cashField(format),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: MizanSpacing.x3),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.gold,
                  foregroundColor: p.onGold,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: blocked
                    ? null
                    : () {
                  final auth = ref.read(authProvider);
                  if (auth.isGuest) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(tr('سجل الدخول عشان تحفظ حساب زكاتك وترجعله', 'Sign in to save your zakat calculation and come back to it'))));
                  }
                },
                child: Text(tr('احفظ الحساب', 'Save calculation')),
              ),
            ],
          );
        },
      ),
    );
  }

  /// تفصيل الحساب (7.6): قراءة لنتيجة المحرك كما هي بلا أي حساب جديد.
  Widget _breakdown(ZakatResult r, MizanFormat format) {
    final p = context.palette;
    final large = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
    Widget line(String label, String value) {
      final lab = Text(label, style: TextStyle(color: p.muted, fontSize: MizanType.s12));
      final val = Text(value, textDirection: TextDirection.ltr, style: TextStyle(color: p.text, fontSize: MizanType.s12));
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Semantics(
          label: '$label: $value',
          excludeSemantics: true,
          child: large
              // خط كبير: التسمية فوق والرقم تحتها كاملًا بلا كسر وسط الرقم.
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  lab,
                  Align(alignment: AlignmentDirectional.centerStart, child: FittedBox(fit: BoxFit.scaleDown, child: val)),
                ])
              : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: lab),
                  const SizedBox(width: MizanSpacing.x2),
                  val,
                ]),
        ),
      );
    }
    final review = r.hasExcludedWealthNote;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        title: Text(tr('تفصيل الحساب', 'Calculation breakdown'), style: TextStyle(color: p.gold, fontSize: MizanType.s14)),
        children: [
          line(tr('الذهب (الخالص ${format.number(r.gold.pureGrams, decimals: 2)} جم)', 'Gold (pure ${format.number(r.gold.pureGrams, decimals: 2)} g)'), format.egpExact(r.gold.valueEgp)),
          line(tr('الفضة (الخالص ${format.number(r.silver.pureGrams, decimals: 2)} جم)', 'Silver (pure ${format.number(r.silver.pureGrams, decimals: 2)} g)'), format.egpExact(r.silver.valueEgp)),
          line(tr('النقد', 'Cash'), format.egpExact(r.cashValueEgp)),
          line(tr('إجمالي مالك', 'Total wealth'), format.egpExact(r.totalWealthEgp)),
          line(tr('النصاب (قيمة 85 جم ذهب خالص)', 'Nisab (value of 85 g pure gold)'), format.egpExact(r.nisabValueEgp)),
          line(tr('الخاضع للزكاة', 'Zakatable amount'), review ? tr('قيد المراجعة', 'Under review') : format.egpExact(r.zakatableEgp)),
          line(tr('النسبة', 'Rate'), '2.5%'),
          line(tr('الزكاة المستحقة', 'Zakat due'), review ? tr('قيد المراجعة', 'Under review') : format.egpExact(r.dueEgp)),
        ],
      ),
    );
  }

  Widget _weightField(String key, String label, Decimal gramPrice, MizanFormat format) {
    final p = context.palette;
    final v = _val(key);
    final err = entryError(_c(key).text);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            // تسمية خارجية ملتفة فوق الحقل (مراجعة 147): التسمية العائمة كانت تتداخل مع الحقل
            // السابق والفاصل عند تركيز الحقل بنص مكبّر؛ هنا لها مساحتها المحجوزة دائمًا.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: Text(label, style: TextStyle(color: p.muted, fontSize: MizanType.s12))),
                const SizedBox(height: 4),
                Semantics(
                  label: label,
                  hint: err, // الرسالة مرتبطة بالحقل لقارئ الشاشة (النص المرئي تحت الصف)
                  child: TextField(
                    key: Key('zakat-field-$key'),
                    controller: _c(key),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.end,
                    decoration: InputDecoration(
                      isDense: true,
                      // الرسالة الكاملة تظهر تحت الصف بعرض كامل (الحقل ضيق: كانت تتقطع)؛ هنا الإطار الأحمر فقط.
                      error: entryError(_c(key).text) == null ? null : const SizedBox.shrink(),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(MizanRadii.sm)),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: MizanSpacing.x2),
          SizedBox(
            width: 110,
            child: Semantics(
              label: v == null ? tr('قيمة $label: لسه مفيش وزن', 'Value of $label: no weight yet') : tr('قيمة $label بالجنيه، تقديرية: ${format.egpExact(v * gramPrice)}', 'Value of $label in EGP, estimated: ${format.egpExact(v * gramPrice)}'),
              excludeSemantics: true,
              child: Text(
              v == null ? '—' : format.egpExact(v * gramPrice),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: p.muted,
                fontSize: MizanType.s12,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            ),
          ),
        ],
      ),
      if (err != null)
        Padding(
          key: Key('zakat-field-error-$key'),
          padding: const EdgeInsets.only(top: 4),
          child: ExcludeSemantics(child: Text(err, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: MizanType.s12, height: 1.4))),
        ),
      ]),
    );
  }

  Widget _cashField(MizanFormat format) {
    final p = context.palette;
    final label = tr('النقد بالجنيه المصري', 'Cash in Egyptian pounds');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
      // تسمية خارجية ملتفة فوق الحقل (مراجعة 147): لا تداخل مع الحقول المجاورة عند التركيز.
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(child: Text(label, style: TextStyle(color: p.muted, fontSize: MizanType.s12))),
          const SizedBox(height: 4),
          Semantics(
            label: label,
            child: TextField(
              key: const Key('zakat-field-cash'),
              controller: _c('cash'),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
              decoration: InputDecoration(
                isDense: true,
                errorText: entryError(_c('cash').text),
                errorMaxLines: 3,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(MizanRadii.sm)),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ],
      ),
    );
  }
}
