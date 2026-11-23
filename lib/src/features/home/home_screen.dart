import 'package:mizan/src/core/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/numfmt.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';
import 'home_portfolio_card.dart';

/// الشاشة الرئيسية (7.3): بطل عيار 21، بطاقات مختارة، روابط سريعة، ترحيب صغير بلا إيموجي.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const _secondary = ['GOLD_24', 'GOLD_18', 'GOLD_POUND', 'SILVER_999', 'USD'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(priceBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return board.when(
      loading: () => const _Skeleton(),
      error: (e, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('حصلت مشكلة في تحميل الأسعار', style: TextStyle(color: p.muted)),
            TextButton(
              onPressed: () => ref.invalidate(priceBoardProvider),
              child: const Text('حاول تاني'),
            ),
          ],
        ),
      ),
      data: (b) {
        final hero = b['GOLD_21'];
        return ListView(
          padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
          children: [
            Text('صباح الفل، ده سعر الذهب دلوقتي',
                style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
            const SizedBox(height: MizanSpacing.x3),
            if (hero != null) _HeroCard(quote: hero, format: format),
            const SizedBox(height: MizanSpacing.x4),
            HomePortfolioCard(board: b),
            for (final code in _secondary)
              if (b[code] != null) ...[
                _MiniAssetCard(quote: b[code]!, format: format),
                const SizedBox(height: MizanSpacing.x2),
              ],
            const SizedBox(height: MizanSpacing.x4),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.gold,
                      foregroundColor: const Color(0xFF17140E),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => context.go('/wallet'),
                    icon: const Icon(Icons.add, size: 20),
                    label: const Text('أضف ذهب للمحفظة'),
                  ),
                ),
                const SizedBox(width: MizanSpacing.x2),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.gold,
                      side: BorderSide(color: p.hairline),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => context.go('/alerts'),
                    icon: const Icon(Icons.notifications_outlined, size: 20),
                    label: const Text('اعمل تنبيه'),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.quote, required this.format});

  final AssetQuote quote;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // سطح متدرج هادئ بلمسة ذهبية خافتة في الزاوية (مرجع «Ember» بهوية ميزان)، يبقى النص بتباين كامل.
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(MizanRadii.lg),
        border: Border.all(color: p.gold.withValues(alpha: 0.28)),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            Color.alphaBlend(p.gold.withValues(alpha: 0.10), p.surface),
            p.surface,
          ],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('ذهب عيار 21 : بيع الكسر',
                      style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                ),
                const EstimatedTag(),
              ],
            ),
            const SizedBox(height: MizanSpacing.x2),
            Text(
              format.egp(quote.sellEgp ?? quote.rawEgpPerGram!),
              textDirection: TextDirection.ltr,
              style: Theme.of(context).textTheme.displayLarge?.copyWith(color: p.gold),
            ),
            const SizedBox(height: MizanSpacing.x1),
            ChangeBadge(changePct: quote.changePct, format: format),
            if (!quote.hidesTradeLines) ...[
              const SizedBox(height: MizanSpacing.x2),
              Text(
                '${format.egp(quote.buyEgp!)} لو هتشتري · ${format.egp(quote.sellEgp!)} لو هتبيع كسر',
                style: TextStyle(color: p.muted, fontSize: MizanType.s12),
              ),
            ],
            // لا رسم بياني هنا: لا يوجد مصدر تاريخ سعر حقيقي بعد، فلا نعرض أرقامًا مختلقة.
            const SizedBox(height: MizanSpacing.x2),
            StampBadge(
              stamp: quote.stamp,
              stale: quote.stale,
              capturedAt: quote.capturedAt,
              fxAsOf: quote.fxAsOf,
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniAssetCard extends StatelessWidget {
  const _MiniAssetCard({required this.quote, required this.format});

  final AssetQuote quote;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = quote.rawEgpPerGram ?? quote.rawEgp;
    return Card(
      child: ListTile(
        title: Text(quote.asset.nameAr, style: TextStyle(color: p.text)),
        subtitle: Text(
          ageLabel(quote.capturedAt, mizanNow()),
          style: TextStyle(color: p.faint, fontSize: MizanType.s12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value == null
                  ? '—'
                  : format.egp(value, decimals: quote.asset.displayDecimals),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: p.text,
                fontSize: MizanType.s20,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: MizanSpacing.x2),
            ChangeBadge(changePct: quote.changePct, format: format),
          ],
        ),
        onTap: () => context.push('/prices/${quote.asset.code}'),
      ),
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListView(
      padding: const EdgeInsets.all(MizanSpacing.x4),
      children: [
        for (var i = 0; i < 4; i++)
          Card(
            child: Container(
              height: i == 0 ? 180 : 72,
              margin: const EdgeInsets.all(MizanSpacing.x4),
              decoration: BoxDecoration(
                color: p.surface2,
                borderRadius: BorderRadius.circular(MizanRadii.sm),
              ),
            ),
          ),
      ],
    );
  }
}
