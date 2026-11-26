import 'package:decimal/decimal.dart';
import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/clock.dart';
import '../../core/format/numfmt.dart' show ageLabel;
import '../../core/assets/catalog.dart';
import '../../core/entry_hint.dart';
import '../../core/money/money.dart';
import '../../data/pricing_service.dart';
import '../../pricing/models.dart';
import '../../data/settings.dart';
import '../../engines/jewelry_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../prices/price_share.dart';
import '../widgets/mizan_widgets.dart';

/// حاسبة المشغولات (7.7): فاتورة المحل المصري بندًا بندًا + مقارنة العيارات.
class JewelryScreen extends ConsumerStatefulWidget {
  const JewelryScreen({super.key});

  @override
  ConsumerState<JewelryScreen> createState() => _JewelryScreenState();
}

class _JewelryScreenState extends ConsumerState<JewelryScreen> {
  final _weight = TextEditingController(text: '4');
  final _makingPerGram = TextEditingController(text: '200');
  final _makingPct = TextEditingController(text: '5');
  int _karat = 21;
  MakingMode _mode = MakingMode.perGram;
  bool _vatOn = true;

  @override
  void dispose() {
    _weight.dispose();
    _makingPerGram.dispose();
    _makingPct.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(freshBoardProvider);
    final demoBoard = board.value?.stamp == SourceStamp.demo;
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: p.bg.withValues(alpha: 0.9),
        title: Text(tr('حاسبة المشغولات', 'Jewelry calculator')),
        actions: [
          if (board.value?['GOLD_$_karat'] != null)
            IconButton(
              tooltip: tr('شارك سعر النهارده', 'Share today\'s price'),
              icon: const Icon(Icons.share_outlined),
              onPressed: () => showPriceShareSheet(context, board.value!['GOLD_$_karat']!),
            ),
        ],
      ),
      body: board.when(
        loading: () => const SkeletonBlocks(heights: [120, 72, 160]),
        error: (e, _) => Center(child: Text(tr('مقدرناش نحمّل الأسعار دلوقتي.', 'Couldn\'t load prices right now.'), style: TextStyle(color: p.muted))),
        data: (b) {
          final q = b['GOLD_$_karat'];
          final raw = q?.rawEgpPerGram;
          if (raw == null) {
            return Center(child: Text(tr('السعر غير متاح', 'Price unavailable'), style: TextStyle(color: p.muted)));
          }
          final blocked = anyEntryError([_weight.text, _mode == MakingMode.perGram ? _makingPerGram.text : _makingPct.text]);
          final weight = parsePositiveDecimal(_weight.text) ?? Decimal.zero;
          final makingValue = _mode == MakingMode.perGram
              ? parsePositiveDecimal(_makingPerGram.text) ?? Decimal.zero
              : parsePositiveDecimal(_makingPct.text) ?? Decimal.zero;
          final scrap = q!.hidesTradeLines ? null : q.sellEgp;
          final inv = const JewelryEngine().invoice(
            weightGrams: weight,
            rawGramPriceEgp: raw,
            makingMode: _mode,
            makingValue: makingValue,
            vatPct: _vatOn ? Decimal.fromInt(14) : Decimal.zero,
            scrapSellGramPriceEgp: scrap,
          );
          final rows = compareKarats(
            weightGrams: weight,
            rawGramPriceByKarat: {
              for (final k in kJewelryKarats) k: b['GOLD_$k']!.rawEgpPerGram!
            },
          );

          return ListView(
            padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
            children: [
              MizanCard( margin: const EdgeInsets.all(4),
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    children: [
                      Builder(builder: (context) {
                        final large = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
                        final field = TextField(
                              controller: _weight,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              textDirection: TextDirection.ltr,
                              textAlign: TextAlign.end,
                              decoration: InputDecoration(
                                labelText: tr('الوزن بالجرام', 'Weight in grams'),
                                labelStyle: TextStyle(color: p.muted),
                                errorText: entryError(_weight.text),
                                errorMaxLines: 5,
                                border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(MizanRadii.sm)),
                              ),
                              onChanged: (_) => setState(() {}),
                            );
                        final karat = DropdownButton<int>(
                            value: _karat,
                            dropdownColor: p.surface2,
                            items: [
                              for (final k in kJewelryKarats)
                                DropdownMenuItem(
                                    value: k,
                                    child: Text(tr('عيار $k', 'Karat $k'), style: TextStyle(color: p.text))),
                            ],
                            onChanged: (v) => setState(() => _karat = v!),
                          );
                        if (large) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [field, const SizedBox(height: MizanSpacing.x2), karat],
                          );
                        }
                        return Row(children: [Expanded(child: field), const SizedBox(width: MizanSpacing.x2), karat]);
                      }),
                      const SizedBox(height: MizanSpacing.x2),
                      Wrap(
                        spacing: MizanSpacing.x2,
                        runSpacing: MizanSpacing.x1,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ChoiceChip(
                            label: Text(tr('جنيه/جرام', 'EGP/gram')),
                            selected: _mode == MakingMode.perGram,
                            onSelected: (_) => setState(() => _mode = MakingMode.perGram),
                          ),
                          ChoiceChip(
                            label: Text(tr('نسبة %', 'Percent %')),
                            selected: _mode == MakingMode.percent,
                            onSelected: (_) => setState(() => _mode = MakingMode.percent),
                          ),
                          FilterChip(
                            label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('ضريبة تقديرية 14%', 'Estimated tax 14%'))),
                            selected: _vatOn,
                            onSelected: (v) => setState(() => _vatOn = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: MizanSpacing.x3),
                      TextField(
                        controller: _mode == MakingMode.perGram ? _makingPerGram : _makingPct,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.end,
                        decoration: InputDecoration(
                          labelText: _mode == MakingMode.perGram
                              ? tr('المصنعية (جنيه للجرام)', 'Making (EGP/gram)')
                              : tr('المصنعية (نسبة من قيمة الذهب)', 'Making (% of gold)'),
                          labelStyle: TextStyle(color: p.muted),
                          errorText: entryError(_mode == MakingMode.perGram ? _makingPerGram.text : _makingPct.text),
                          errorMaxLines: 5,
                          border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(MizanRadii.sm)),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: MizanSpacing.x3),
              if (blocked) _blockedCard(p) else MizanCard( margin: const EdgeInsets.all(4),
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    children: [
                      // مصدر السعر وعمره ظاهران دائمًا؛ وعند القِدم سطر صريح بأن الأرقام ليست سعر اللحظة.
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: StampBadge(stamp: q.stamp, stale: q.stale, capturedAt: q.capturedAt, fxAsOf: q.fxAsOf),
                      ),
                      if (q.stale != StaleLevel.fresh)
                        Padding(
                          key: const Key('jewelry-stale-note'),
                          padding: const EdgeInsets.only(top: MizanSpacing.x1, bottom: MizanSpacing.x2),
                          child: Text(
                            q.stale == StaleLevel.outdated
                                ? tr('السعر ده قديم (${ageLabel(q.capturedAt, mizanNow())}). الإجمالي تقدير على آخر سعر معروف، مش سعر دلوقتي، وبيع الكسر والخسارة مخفيين.', 'This price is old (${ageLabel(q.capturedAt, mizanNow())}). The total is an estimate on the last known price, not today\'s price, and scrap sale and loss are hidden.')
                                : tr('السعر ده متأخر (${ageLabel(q.capturedAt, mizanNow())}). الأرقام تقدير على آخر سعر معروف مش سعر لحظي.', 'This price is delayed (${ageLabel(q.capturedAt, mizanNow())}). Numbers are an estimate on the last known price, not a live price.'),
                            style: TextStyle(color: p.warn, fontSize: MizanType.s12, height: 1.5),
                          ),
                        ),
                      _line(tr('قيمة الذهب الخام', 'Raw gold value'), format.egp(inv.rawGoldEgp), p),
                      _line(tr('المصنعية', 'Making charge'), format.egp(inv.makingEgp), p),
                      _line(tr('ضريبة تقديرية على المصنعية (نسبة تدخلها انت — مش قاعدة قانونية مؤكدة)', 'Estimated tax on the making charge (a rate you enter, not a confirmed legal rule)'), format.egp(inv.vatEgp), p),
                      Divider(color: p.hairline),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: MizanSpacing.x2,
                        runSpacing: MizanSpacing.x1,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(tr('الإجمالي «لو هتشتري»', 'Total "if you buy"'),
                                    style: TextStyle(
                                        color: p.text,
                                        fontSize: MizanType.s16,
                                        fontWeight: FontWeight.w600)),
                              ),
                              const SizedBox(width: 6),
                              const EstimatedTag(),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (demoBoard)
                                Text(tr('تجريبي ', 'Demo '), style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(format.egp(inv.buyTotalEgp),
                                      textDirection: TextDirection.ltr,
                                      style: TextStyle(
                                          color: p.gold,
                                          fontSize: MizanType.s20,
                                          fontWeight: FontWeight.w600,
                                          fontFeatures: const [FontFeature.tabularFigures()])),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (inv.scrapSellEgp != null && inv.lossVsInvoiceEgp != null && inv.lossPct != null) ...[
                        Divider(color: p.hairline),
                        _line(tr('«لو هتبيع كسر»', '"If you sell as scrap"'), format.egp(inv.scrapSellEgp!), p),
                        _line(
                          tr('الخسارة مقابل الفاتورة', 'Loss versus the invoice'),
                          '${format.egp(inv.lossVsInvoiceEgp!)} (${format.percent(inv.lossPct!)})',
                          p,
                        ),
                        Text(
                          tr('المحل بيرجعلك سعر المعدن بس، المصنعية بتتحسب خسارة عند البيع', 'The shop pays back only the metal price; the making charge counts as a loss when you sell'),
                          style: TextStyle(color: p.faint, fontSize: MizanType.s12),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: MizanSpacing.x3),
              if (blocked) const SizedBox.shrink() else MizanCard( margin: const EdgeInsets.all(4),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(MizanSpacing.x3),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(tr('مقارنة العيارات لنفس الوزن', 'Karats compared for the same weight'),
                            style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                      ),
                    ),
                    for (final r in rows) ...[
                      Divider(color: p.hairline, height: 1),
                      ListTile(
                        title: Text(tr('عيار ${r.karat}', 'Karat ${r.karat}'),
                            style: TextStyle(
                                color: r.karat == _karat ? p.gold : p.text,
                                fontSize: MizanType.s14)),
                        // تصغير بدل كسر الرقم داخل السطر عند العرض الضيق والخط الكبير.
                        subtitle: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(format.egp(r.gramPriceEgp),
                                textDirection: TextDirection.ltr,
                                style: TextStyle(color: p.faint, fontSize: MizanType.s12))),
                        trailing: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.5),
                          child: FittedBox(fit: BoxFit.scaleDown, child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (r.isPriciest)
                              Text(tr('الأغلى ', 'Highest '), style: TextStyle(color: p.up, fontSize: MizanType.s12)),
                            if (r.isCheapest)
                              Text(tr('الأرخص ', 'Lowest '), style: TextStyle(color: p.down, fontSize: MizanType.s12)),
                            Text(format.egp(r.valueEgp),
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                    color: p.text,
                                    fontFeatures: const [FontFeature.tabularFigures()])),
                          ],
                        )),
                        ),
                        onTap: () => setState(() => _karat = r.karat),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _blockedCard(MizanPalette p) => MizanCard( margin: const EdgeInsets.all(4),
        key: const Key('jewelry-blocked'),
        child: Padding(
          padding: const EdgeInsets.all(MizanSpacing.x4),
          child: Text(
            tr('في رقم مش مفهوم فوق. صحّحه الأول: الكسر بنقطة (1.5) والفاصلة للآلاف فقط (1,500). مفيش فاتورة لحد ما تصحح.',
                'A number above is not understood. Fix it first: decimals with a dot (1.5), a comma only for thousands (1,500). No invoice is shown until then.'),
            style: TextStyle(color: p.warn, fontSize: MizanType.s14, height: 1.5),
          ),
        ),
      );

  Widget _line(String label, String value, MizanPalette p) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
      child: Row(
        children: [
          Flexible(
            child: Text(label,
                style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
          ),
          const SizedBox(width: MizanSpacing.x2),
          Text(value,
              textDirection: TextDirection.ltr,
              style: TextStyle(color: p.text, fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
    );
  }
}
