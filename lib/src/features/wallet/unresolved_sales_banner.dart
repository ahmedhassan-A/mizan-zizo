import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/sync_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// تنبيه في المحفظة: بيع حقيقي سُجّل على جهاز آخر وتم التراجع عنه من الدفتر بسبب تعارض مزامنة
/// ولم يُحسم بعد، فإجمالي المبيعات والربح المحقق وأوزان الأكياس هنا قد لا تشمله.
class UnresolvedSalesBanner extends ConsumerWidget {
  const UnresolvedSalesBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(unresolvedSaleConflictsProvider);
    if (n == 0) return const SizedBox.shrink();
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: MizanSpacing.x3),
      child: Semantics(
        button: true,
        label: tr('فيه $n ${n == 1 ? 'بيع' : 'مبيعات'} مش محسوبة في الدفتر. افتح التعارضات', '$n ${n == 1 ? 'sale is' : 'sales are'} not counted in the ledger. Open conflicts'),
        onTap: () => context.push('/sync-conflicts'),
        child: ExcludeSemantics(
          child: InkWell(
            key: const Key('unresolved-sales-banner'),
            borderRadius: BorderRadius.circular(MizanRadii.lg),
            onTap: () => context.push('/sync-conflicts'),
            child: Ink(
              padding: const EdgeInsets.all(MizanSpacing.x3),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(MizanRadii.lg),
                border: Border.all(color: p.gold.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.gold),
                  const SizedBox(width: MizanSpacing.x3),
                  Expanded(
                    child: Text(
                      n == 1
                          ? tr('فيه بيع واحد اتسجّل على جهاز تاني واتشال من الدفتر بسبب تعارض. الربح المحقق وأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعه وسجّله أو أكّد إنه مكرر.',
                              'One sale recorded on another device was removed from the ledger because of a conflict. Realised profit, piece weights and totals here may be inaccurate. Review it and record it again, or confirm it is a duplicate.')
                          : tr('فيه $n مبيعات اتسجّلت على جهاز تاني واتشالت من الدفتر بسبب تعارض. الربح المحقق وأوزان الأكياس والإجماليات هنا ممكن تكون مش دقيقة. راجعها وسجّلها أو أكّد إنها مكررة.',
                              '$n sales recorded on another device were removed from the ledger because of a conflict. Realised profit, piece weights and totals here may be inaccurate. Review them and record them again, or confirm they are duplicates.'),
                      style: TextStyle(color: p.text, fontSize: MizanType.s14, height: 1.6),
                    ),
                  ),
                  const SizedBox(width: MizanSpacing.x2),
                  Icon(UiLang.chevron, color: p.faint),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
