import 'package:mizan/src/core/clock.dart';
import '../../core/ui_lang.dart';
import '../../../l10n/strings_ext.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

/// شاشة الأسعار (7.1): أهم شاشة في التطبيق.
class PricesScreen extends ConsumerStatefulWidget {
  const PricesScreen({super.key});

  @override
  ConsumerState<PricesScreen> createState() => _PricesScreenState();
}

class _PricesScreenState extends ConsumerState<PricesScreen> {
  int _segment = 0; // ذهب / فضة / عملات
  String _query = '';

  static const _segments = ['ذهب', 'فضة', 'عملات'];

  bool _inSegment(AssetDef a) => switch (_segment) {
        0 => a.kind == AssetKind.goldGram || a.kind == AssetKind.goldPiece,
        1 => a.kind == AssetKind.silverGram,
        _ => a.kind == AssetKind.currency,
      };

  @override
  Widget build(BuildContext context) {
    final board = ref.watch(freshBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return board.when(
      loading: () => const SkeletonBlocks(heights: [48, 88, 88, 88, 88]),
      error: (e, _) => Center(
        child: TextButton(
          onPressed: () => ref.invalidate(priceBoardProvider),
          child: Text(context.t.retry),
        ),
      ),
      data: (b) {
        final assets = kAssets
            .where(_inSegment)
            .where((a) => _query.isEmpty || a.label.contains(_query))
            .toList();
        final hero = _segment == 0 ? b['GOLD_21'] : null;
        return RefreshIndicator(
         onRefresh: () => _refreshBoard(ref),
         child: ListView(
          padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
          children: [
            SegmentedButton<int>(
              segments: [
                for (var i = 0; i < _segments.length; i++)
                  ButtonSegment(value: i, label: FittedBox(fit: BoxFit.scaleDown, child: Text([context.t.pricesSegGold, context.t.pricesSegSilver, context.t.pricesSegCurrencies][i]))),
              ],
              selected: {_segment},
              onSelectionChanged: (s) => setState(() => _segment = s.first),
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith(
                    (st) => st.contains(WidgetState.selected) ? p.gold : p.surface),
                foregroundColor: WidgetStateProperty.resolveWith((st) =>
                    st.contains(WidgetState.selected) ? p.onGold : p.text),
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
            TextField(
              textDirection: UiLang.dir,
              decoration: InputDecoration(
                hintText: context.t.searchByName,
                hintStyle: TextStyle(color: p.faint),
                prefixIcon: Icon(Icons.search, color: p.faint),
                filled: true,
                fillColor: p.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(MizanRadii.md),
                  borderSide: BorderSide(color: p.hairline),
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            if (hero != null) ...[
              const SizedBox(height: MizanSpacing.x3),
              _PricesHero(quote: hero, format: format),
            ],
            const SizedBox(height: MizanSpacing.x3),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < assets.length; i++) ...[
                    if (i > 0) Divider(color: p.hairline, height: 1),
                    _AssetRow(quote: b[assets[i].code], asset: assets[i], format: format),
                  ],
                ],
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
            Card(
              child: ListTile(
                leading: Icon(Icons.calculate_outlined, color: p.gold),
                title: Text(context.t.jewelryCalc, style: TextStyle(color: p.text)),
                trailing: Icon(UiLang.chevron, color: p.faint),
                onTap: () => context.push('/jewelry'),
              ),
            ),
          ],
        ));
      },
    );
  }
}

class _PricesHero extends StatelessWidget {
  const _PricesHero({required this.quote, required this.format});

  final AssetQuote quote;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(context.t.heroLabel,
                      style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                ),
                const EstimatedTag(),
              ],
            ),
            const SizedBox(height: MizanSpacing.x2),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  format.egp(quote.sellEgp ?? quote.rawEgpPerGram!),
                  textDirection: TextDirection.ltr,
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(color: p.gold),
                ),
              ),
            ),
            ChangeBadge(changePct: quote.changePct, format: format),
            if (!quote.hidesTradeLines) ...[
              const SizedBox(height: MizanSpacing.x2),
              Text(
                context.t.tradeLines(format.egp(quote.buyEgp!), format.egp(quote.sellEgp!)),
                style: TextStyle(color: p.muted, fontSize: MizanType.s12),
              ),
            ],
            const SizedBox(height: MizanSpacing.x3),
            StampBadge(stamp: quote.stamp, stale: quote.stale, capturedAt: quote.capturedAt, fxAsOf: quote.fxAsOf),
          ],
        ),
      ),
    );
  }
}

class _AssetRow extends StatelessWidget {
  const _AssetRow({required this.quote, required this.asset, required this.format});

  final AssetQuote? quote;
  final AssetDef asset;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = quote == null ? null : (quote!.rawEgpPerGram ?? quote!.rawEgp);
    return InkWell(
      onTap: () => context.push('/prices/${asset.code}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Builder(builder: (context) {
          // خط كبير: الاسم بعرض كامل فوق صف السعر بدل قصّه بنقاط.
          final large = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
          final name = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(asset.label, style: TextStyle(color: p.text, fontSize: MizanType.s14)),
              if (quote != null)
                Text(ageLabel(quote!.capturedAt, mizanNow()),
                    style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
            ],
          );
          final price = FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value == null ? '—' : format.egp(value, decimals: asset.displayDecimals),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: p.text,
                fontSize: MizanType.s16,
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          );
          final trailing = [
            ChangeBadge(changePct: quote?.changePct, format: format),
            Icon(UiLang.chevron, color: p.faint, size: 20),
          ];
          if (large) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                name,
                const SizedBox(height: MizanSpacing.x1),
                Row(children: [Flexible(child: price), const SizedBox(width: MizanSpacing.x2), ...trailing]),
              ],
            );
          }
          return Row(children: [
            Expanded(child: name),
            Flexible(child: price),
            const SizedBox(width: MizanSpacing.x2),
            ...trailing,
          ]);
        }),
      ),
    );
  }
}

/// سحب للتحديث: يعيد جلب اللوحة عبر نفس المزود (حدود المصدر وتراجع 429 داخله)، ويبقي آخر قيمة عند الفشل.
Future<void> _refreshBoard(WidgetRef ref) async {
  ref.invalidate(priceBoardProvider);
  try {
    await ref.read(priceBoardProvider.future);
  } catch (_) {
    // الخطأ يظهر في حالة الشاشة نفسها.
  }
}
