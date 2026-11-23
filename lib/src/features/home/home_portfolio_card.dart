import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/portfolio_providers.dart';
import '../../data/settings.dart';
import '../../engines/portfolio_engine.dart';
import '../../pricing/models.dart';
import '../../data/sync_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

/// ملخص محفظتك على الرئيسية: أرقامه من قطع المستخدم المسجّلة فقط، بنفس حساب شاشة المحفظة
/// (الوزن × سعر «بيع الكسر» الصالح). لا يظهر بلا قطع، ولا يُعرض أي رقم لقطعة بلا سعر صالح.
class HomePortfolioCard extends ConsumerWidget {
  const HomePortfolioCard({super.key, required this.board});

  final PriceBoard board;

  static const _engine = PortfolioEngine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bags = ref.watch(bagsProvider).value;
    if (bags == null || bags.isEmpty) return const SizedBox.shrink();
    final format = ref.watch(formatProvider);
    final unresolvedSales = ref.watch(unresolvedSaleConflictsProvider);
    final p = context.palette;

    var total = Decimal.zero;
    var priced = 0;
    var unpriced = 0;
    var anyStale = false;
    final stamps = <SourceStamp>{};
    for (final b in bags) {
      final q = board[b.assetCode];
      final sell = q?.sellEgp ?? q?.rawEgpPerGram;
      if (sell == null) {
        unpriced++;
      } else {
        priced++;
        stamps.add(q!.stamp);
        if (q.stale != StaleLevel.fresh) anyStale = true;
        total += _engine.estimatedValue(grams: b.weightGrams, scrapSellEgpPerGram: sell);
      }
    }
    // الأساس يُذكر صراحة: السعر العالمي المشتق ليس عرض صايغ محلي.
    final basis = stamps.contains(SourceStamp.demo)
        ? 'بيانات تجريبية'
        : stamps.contains(SourceStamp.local)
            ? 'مبني على سعر محلي مغذّى'
            : 'مبني على السعر العالمي المشتق، مش عرض صايغ';

    return Padding(
      padding: const EdgeInsets.only(bottom: MizanSpacing.x4),
      child: Semantics(
        button: true,
        onTap: () => context.go('/wallet'),
        label: priced == 0
            ? 'محفظتك، لا يوجد سعر صالح لقطعك الآن، افتح المحفظة'
            : 'محفظتك، القيمة التقديرية ${format.egpExact(total)}، افتح المحفظة. $basis',
        hint: unresolvedSales > 0 ? 'تنبيه: فيه $unresolvedSales ${unresolvedSales == 1 ? 'بيع' : 'مبيعات'} مش محسوبة في الدفتر، فأوزان الأكياس والإجماليات ممكن تكون مش دقيقة' : null,
        child: ExcludeSemantics(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(MizanRadii.lg),
              border: Border.all(color: p.hairline),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(MizanRadii.lg),
                onTap: () => context.go('/wallet'),
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text('محفظتك', style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                            const SizedBox(width: MizanSpacing.x2),
                            const EstimatedTag(),
                          ],
                        ),
                        const SizedBox(height: MizanSpacing.x1),
                        if (priced > 0) ...[
                          Text(
                            format.egpExact(total),
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              color: p.text,
                              fontSize: MizanType.s20,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: MizanSpacing.x1),
                            child: Text(basis, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                          ),
                          if (anyStale)
                            Padding(
                              padding: const EdgeInsets.only(top: MizanSpacing.x1),
                              child: Text('بعض الأسعار متأخرة، القيمة قد تكون قديمة',
                                  style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                            ),
                        ] else
                          Text('مفيش سعر صالح لقطعك دلوقتي، فمفيش إجمالي',
                              style: TextStyle(color: p.text, fontSize: MizanType.s14)),
                        if (unresolvedSales > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: MizanSpacing.x1),
                            child: Text(
                              unresolvedSales == 1
                                  ? 'فيه بيع مش محسوب في الدفتر، فأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعه من المحفظة.'
                                  : 'فيه $unresolvedSales مبيعات مش محسوبة في الدفتر، فأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعها من المحفظة.',
                              style: TextStyle(color: p.gold, fontSize: MizanType.s12, height: 1.5),
                            ),
                          ),
                        if (unpriced > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: MizanSpacing.x1),
                            child: Text(priced == 0 ? 'عدد القطع: $unpriced' : 'مستثنى $unpriced قطعة بلا سعر صالح',
                                style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_left, color: p.faint),
                ],
              ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
