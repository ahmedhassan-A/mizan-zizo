import 'dart:typed_data';
import '../../core/ui_lang.dart';

import 'package:decimal/decimal.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format/numfmt.dart';
import '../../core/assets/catalog.dart';
import '../../core/clock.dart';
import '../../data/settings.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';
import '../zakat/zakat_share.dart' show captureCardPng;

String get kPriceShareDisclaimer => tr('تقديري وللاسترشاد. مش سعر محل بعينه.', 'Estimate for guidance. Not any specific shop price.');

/// سطر المصدر المكتوب على البطاقة نفسها حتى لا تُقرأ كعرض صائغ حين تنفصل عن التطبيق.
String priceShareProvenance(SourceStamp s, {bool currency = false}) => currency && s != SourceStamp.demo
    ? tr('سعر صرف مرجعي، مش سعر بنك ولا مكتب صرافة بعينه.', 'Reference exchange rate, not the rate of any specific bank or exchange office.')
    : switch (s) {
      SourceStamp.global => tr('محسوب من السعر العالمي × سعر الدولار، مش عرض صائغ ولا سعر عملية فعلية.', 'Calculated from the global price x the dollar rate. Not a jeweler offer or an actual transaction price.'),
      SourceStamp.local => tr('سعر سوق محلي تقديري، مش مرخص رسميًّا ومش عرض صائغ بعينه.', 'Estimated local market price. Not officially licensed and not a specific jeweler offer.'),
      SourceStamp.demo => tr('بيانات تجريبية، مش أسعار حقيقية.', 'Demo data, not real prices.'),
    };

/// الرقم الكبير: «لو هتبيع كسر» للمعادن، وإلا السعر الخام (العملات). null = لا شيء يُشارَك.
Decimal? priceShareHeadline(AssetQuote q) => q.sellEgp ?? q.rawEgp ?? q.rawEgpPerGram;

/// القِدم الفعلي وقت الرسم: الأسوأ بين ما اشتُقّ مع السعر والعمر الحقيقي لـ capturedAt الآن،
/// فلا تدّعي البطاقة حداثة وعمر البيانات تجاوز الحد.
StaleLevel priceShareStale(AssetQuote q, [DateTime? now]) {
  final live = staleLevelOf(q.capturedAt, now ?? mizanNow());
  return live.index > q.stale.index ? live : q.stale;
}

/// سطور البطاقة. لا تُصنع أرقام: لو السعر قديم (أكثر من 6 ساعات) تختفي الأرقام
/// وتبقى علامة القِدم، وسعر العرض هو «لو هتبيع كسر» كما في المواصفة.
List<String> priceShareLines(AssetQuote q, MizanFormat format, DateTime date, {StaleLevel? stale}) {
  final hide = (stale ?? priceShareStale(q)) == StaleLevel.outdated;
  final d =
      '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')} '
      '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  return [
    if (hide)
      tr('السعر قديم ومش محدّث، فمفيش رقم معروض', 'The price is old and not updated, so no number is shown')
    else if (q.sellEgp != null && q.buyEgp != null) ...[
      tr('لو هتبيع كسر (تقدير): ${format.egp(q.sellEgp!)}', 'If you sell scrap (estimate): ${format.egp(q.sellEgp!)}'),
      tr('لو هتشتري (تقدير): ${format.egp(q.buyEgp!)}', 'If you buy (estimate): ${format.egp(q.buyEgp!)}'),
    ] else if (priceShareHeadline(q) != null)
      tr('السعر: ${format.egp(priceShareHeadline(q)!, decimals: q.asset.displayDecimals)}', 'Price: ${format.egp(priceShareHeadline(q)!, decimals: q.asset.displayDecimals)}'),
    tr('آخر تحديث: $d', 'Last update: $d'),
  ];
}

/// البطاقة 4:5 (360×450 منطقيًّا، تُلتقط ×3 = 1080×1350).
class PriceShareCard extends StatelessWidget {
  const PriceShareCard({super.key, required this.quote, required this.format, required this.light, this.displayTime});

  /// الوقت المعروض (افتراضيًّا وقت الجهاز المحلي لـ capturedAt، لا UTC). للاختبار الحتمي فقط.
  final DateTime? displayTime;

  final AssetQuote quote;
  final MizanFormat format;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final theme = light ? MizanTheme.light() : MizanTheme.dark();
    return Theme(
      data: theme,
      child: Builder(builder: (context) {
        final p = context.palette;
        final stale = priceShareStale(quote);
        final hide = stale == StaleLevel.outdated;
        final lines = priceShareLines(quote, format, displayTime ?? quote.capturedAt.toLocal(), stale: stale);
        return Directionality(
          textDirection: UiLang.dir,
          // بطاقة مشاركة بمقاس ثابت (صورة تُلتقط): نثبّت مقياس الخط داخلها كي
          // لا يكسر خط ×2 لوحة 360×450 — إتاحة الوصول تخص شاشة العرض لا الصورة.
          child: MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
            child: Container(
            width: 360,
            height: 450,
            padding: const EdgeInsets.all(MizanSpacing.x5),
            decoration: BoxDecoration(
              color: p.bg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: p.hairline),
            ),
            child: DefaultTextStyle(
              style: TextStyle(color: p.text, fontFamily: 'IBMPlexSansArabic'),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(tr('ميزان', 'Mizan'),
                        style: TextStyle(color: p.gold, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    const EstimatedTag(),
                  ]),
                  const Spacer(),
                  Text(quote.asset.label, style: TextStyle(color: p.muted, fontSize: MizanType.s16)),
                  const SizedBox(height: MizanSpacing.x2),
                  if (!hide)
                    Text(format.egp(priceShareHeadline(quote)!, decimals: quote.sellEgp != null ? 0 : quote.asset.displayDecimals),
                        textDirection: TextDirection.ltr,
                        style: TextStyle(color: p.text, fontSize: 44, fontWeight: FontWeight.w600)),
                  const SizedBox(height: MizanSpacing.x2),
                  if (!hide) ChangeBadge(changePct: quote.changePct, format: format),
                  const SizedBox(height: MizanSpacing.x4),
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(l, style: TextStyle(color: p.text, fontSize: MizanType.s14)),
                    ),
                  const Spacer(),
                  StampBadge(
                      stamp: quote.stamp, stale: stale, capturedAt: quote.capturedAt, fxAsOf: quote.fxAsOf, onTap: () {}),
                  const SizedBox(height: MizanSpacing.x2),
                  Text(priceShareProvenance(quote.stamp, currency: quote.asset.kind == AssetKind.currency),
                      style: TextStyle(color: p.muted, fontSize: MizanType.s12, height: 1.5)),
                  const SizedBox(height: MizanSpacing.x1),
                  Text(kPriceShareDisclaimer,
                      style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.6)),
                ],
              ),
            ),
          ),
          ),
        );
      }),
    );
  }
}

Future<void> showPriceShareSheet(BuildContext context, AssetQuote quote) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
    context: context,
    isScrollControlled: true,
    builder: (_) => _PriceShareSheet(quote: quote),
  );
}

class _PriceShareSheet extends ConsumerStatefulWidget {
  const _PriceShareSheet({required this.quote});
  final AssetQuote quote;
  @override
  ConsumerState<_PriceShareSheet> createState() => _PriceShareSheetState();
}

class _PriceShareSheetState extends ConsumerState<_PriceShareSheet> {
  final _key = GlobalKey();
  bool _light = false;
  bool _sharing = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(MizanSpacing.x5),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('معاينة البطاقة قبل المشاركة', 'Card preview before sharing'),
            style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: MizanSpacing.x3),
        // البطاقة 360 عرضًا ثابتًا للالتقاط؛ على شاشة 360 تُصغَّر بصريًا فقط
        // (FittedBox خارج حدود الالتقاط فلا يتغيّر خرج الصورة).
        Center(
          child: FittedBox(
            child: RepaintBoundary(
              key: _key,
              child: PriceShareCard(quote: widget.quote, format: format, light: _light),
            ),
          ),
        ),
        SwitchListTile(
          value: _light,
          onChanged: (v) => setState(() => _light = v),
          title: Text(tr('ثيم فاتح', 'Light theme'), style: TextStyle(color: p.text)),
          activeThumbColor: p.gold,
        ),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: p.onGold),
            onPressed: _sharing ? null : _share,
            icon: const Icon(Icons.share_outlined, size: 18),
            label: Text(_sharing ? tr('بيترسم…', 'Drawing…') : tr('شارك البطاقة', 'Share the card')),
          ),
        ),
        // إخلاء المسؤولية نصًّا حيًّا خارج الصورة المثبّتة: يكبر مع خط ×2
        // ويُقرأ بقارئ الشاشة — البطاقة نفسها لوحة تصوير ثابتة (12.4).
        const SizedBox(height: MizanSpacing.x3),
        Text(priceShareProvenance(widget.quote.stamp, currency: widget.quote.asset.kind == AssetKind.currency),
            style: TextStyle(color: p.muted, fontSize: MizanType.s12, height: 1.5)),
        const SizedBox(height: MizanSpacing.x1),
        Text(kPriceShareDisclaimer, style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.6)),
      ]),
    );
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      // لحظة الالتقاط: أعد بناء البطاقة على الوقت الحالي أولًا، فلا تُلتقط بقِدم قديم المعاينة.
      setState(() {});
      await WidgetsBinding.instance.endOfFrame;
      final Uint8List png = await captureCardPng(_key);
      await SharePlus.instance.share(
        ShareParams(files: [XFile.fromData(png, mimeType: 'image/png', name: 'mizan-price.png')]),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
