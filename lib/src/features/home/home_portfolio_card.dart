import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/portfolio_providers.dart';
import '../../data/settings.dart';
import '../../engines/portfolio_engine.dart';
import '../../pricing/models.dart';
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
    final p = context.palette;

    var total = Decimal.zero;
    var priced = 0;
    var unpriced = 0;
    for (final b in bags) {
      final q = board[b.assetCode];
      final sell = q?.sellEgp ?? q?.rawEgpPerGram;
      if (sell == null) {
        unpriced++;
      } else {
        priced++;
        total += _engine.estimatedValue(grams: b.weightGrams, scrapSellEgpPerGram: sell);
      }
    }
    if (priced == 0) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: MizanSpacing.x4),
      child: Semantics(
        button: true,
        onTap: () => context.go('/wallet'),
        label: 'محفظتك، القيمة التقديرية ${format.egpExact(total)}، افتح المحفظة',
        child: ExcludeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(MizanRadii.lg),
            onTap: () => context.go('/wallet'),
            child: Ink(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(MizanRadii.lg),
                border: Border.all(color: p.hairline),
              ),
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
                        if (unpriced > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: MizanSpacing.x1),
                            child: Text('مستثنى $unpriced قطعة بلا سعر صالح',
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
    );
  }
}
