import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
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
import 'zakat_pdf.dart' show kZakatExcludedNote, kZakatHawlNote;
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
    final board = ref.watch(priceBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(backgroundColor: p.bg.withValues(alpha: 0.9), title: const Text('حاسبة الزكاة')),
      body: board.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('مقدرناش نحمّل الأسعار دلوقتي.', style: TextStyle(color: p.muted))),
        data: (b) {
          final gold24 = b['GOLD_24']?.rawEgpPerGram;
          // غياب الأسعار: لا حساب على أرقام قديمة أو معدومة (7.6 STALE_DATA).
          if (gold24 == null || b['GOLD_24']!.stale == StaleLevel.outdated) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(MizanSpacing.x6),
                child: Text(
                  'الأسعار قديمة أو غير متاحة، مش هينفع نحسب على أرقام قديمة',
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
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('إجمالي مالك: ${format.egpExact(result.totalWealthEgp)}',
                          style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                      const SizedBox(height: MizanSpacing.x1),
                      Text('النصاب النهارده: ${format.egpExact(result.nisabValueEgp)}',
                          style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                      const SizedBox(height: MizanSpacing.x2),
                      if (result.hasExcludedWealthNote) ...[
                        Text(
                            'ملحوظة: ${format.egpExact(result.excludedEgp)} من مالك مدخلتش الحساب. $kZakatExcludedNote',
                            style: TextStyle(color: p.warn, fontSize: MizanType.s12, height: 1.5)),
                        const SizedBox(height: MizanSpacing.x2),
                      ],
                      if (result.hasExcludedWealthNote)
                        Text('حساب الزكاة قيد المراجعة ومش نهائي — راجع جهة الفتوى',
                            style: TextStyle(color: p.warn, fontSize: MizanType.s16, fontWeight: FontWeight.w600))
                      else if (result.reached)
                        Text('مالك بلغ النصاب، زكاتك: ${format.egpExact(result.dueEgp)}',
                            style: TextStyle(
                                color: p.up,
                                fontSize: MizanType.s20,
                                fontWeight: FontWeight.w600))
                      else
                        Text('مالك لسه أقل من النصاب، ومفيش زكاة مستحقة — والصدقة مستحبة',
                            style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                      const SizedBox(height: MizanSpacing.x2),
                      // الأساس الشرعي ظاهر دائمًا بلا طي (7.6).
                      Text(
                        'النصاب = 85 جرام ذهب خالص (عيار 24) بحساب سعر النهارده، والعيارات تُحسب بخالصها (الوزن × العيار ÷ 24). الذهب والنقد يتضموا في وعاء واحد نصابه قيمة 85 جرام ذهب. وفي مصادر منها ابن باز وابن عثيمين وإسلام ويب قول تاني: الأقل من نصابي الذهب والفضة، والحاسبة مش بتاخد بيه. الأساس على نصي إسلام ويب (فتويا 514738 و205648). الخلاف موثق: موقع ابن باز يذكر 92 جرامًا، وورد الرقمان في نصوص ابن عثيمين. $kZakatHawlNote للاسترشاد، راجع جهة الفتوى.',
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
                            label: Text('سجل الزكاة', style: TextStyle(color: p.gold)),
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
                                label: Text('اطبع أو حمّل PDF', style: TextStyle(color: p.gold)),
                              )
                            : Tooltip(
                                message: 'احسب الأول',
                                child: TextButton.icon(
                                  onPressed: null,
                                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                                  label: const Text('اطبع أو حمّل PDF'),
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
                                label: Text('شارك النتيجة', style: TextStyle(color: p.gold)),
                              )
                            : Tooltip(
                                message: 'احسب الأول',
                                child: TextButton.icon(
                                  onPressed: null,
                                  icon: const Icon(Icons.share_outlined, size: 18),
                                  label: const Text('شارك النتيجة'),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: MizanSpacing.x3),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('الذهب بالجرام', style: TextStyle(color: p.gold, fontSize: MizanType.s16)),
                      for (final k in kJewelryKarats)
                        _weightField('g$k', 'عيار $k', goldPrices[k]!, format),
                      Divider(color: p.hairline),
                      Text('الفضة بالجرام', style: TextStyle(color: p.silver, fontSize: MizanType.s16)),
                      for (final f in kZakatSilverPurities)
                        _weightField('s$f', 'نقاء $f', silverPrices[f]!, format),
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
                  foregroundColor: const Color(0xFF17140E),
                  minimumSize: const Size(0, 44),
                ),
                onPressed: () {
                  final auth = ref.read(authProvider);
                  if (auth.isGuest) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('سجل الدخول عشان تحفظ حساب زكاتك وترجعله')));
                  }
                },
                child: const Text('احفظ الحساب'),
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
        title: Text('تفصيل الحساب', style: TextStyle(color: p.gold, fontSize: MizanType.s14)),
        children: [
          line('الذهب (الخالص ${format.number(r.gold.pureGrams, decimals: 2)} جم)', format.egpExact(r.gold.valueEgp)),
          line('الفضة (الخالص ${format.number(r.silver.pureGrams, decimals: 2)} جم)', format.egpExact(r.silver.valueEgp)),
          line('النقد', format.egpExact(r.cashValueEgp)),
          line('إجمالي مالك', format.egpExact(r.totalWealthEgp)),
          line('النصاب (قيمة 85 جم ذهب خالص)', format.egpExact(r.nisabValueEgp)),
          line('الخاضع للزكاة', review ? 'قيد المراجعة' : format.egpExact(r.zakatableEgp)),
          line('النسبة', '2.5%'),
          line('الزكاة المستحقة', review ? 'قيد المراجعة' : format.egpExact(r.dueEgp)),
        ],
      ),
    );
  }

  Widget _weightField(String key, String label, Decimal gramPrice, MizanFormat format) {
    final p = context.palette;
    final v = _val(key);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _c(key),
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
              decoration: InputDecoration(
                labelText: label,
                labelStyle: TextStyle(color: p.muted),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(MizanRadii.sm)),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(width: MizanSpacing.x2),
          SizedBox(
            width: 110,
            child: Semantics(
              label: v == null ? 'قيمة $label: لسه مفيش وزن' : 'قيمة $label بالجنيه، تقديرية: ${format.egpExact(v * gramPrice)}',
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
    );
  }

  Widget _cashField(MizanFormat format) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
      child: TextField(
        controller: _c('cash'),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.end,
        decoration: InputDecoration(
          labelText: 'النقد بالجنيه المصري',
          labelStyle: TextStyle(color: p.muted),
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(MizanRadii.sm)),
        ),
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}
