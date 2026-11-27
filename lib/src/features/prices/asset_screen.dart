import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/strings_ext.dart';

import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../data/interstitial_ad.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../alerts/alerts_home.dart';
import '../widgets/mizan_widgets.dart';
import 'gold_ohlc_card.dart';
import 'history_chart.dart';
import 'price_share.dart';

/// صفحة الأصل (7.2).
class AssetScreen extends ConsumerWidget {
  const AssetScreen({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(freshBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return _BreakAd(
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: p.bg.withValues(alpha: 0.9),
          title: Text(kAssetByCode[code]?.label ?? code),
          actions: [
            if (board.value?[code] != null &&
                priceShareHeadline(board.value![code]!) != null)
              IconButton(
                tooltip: context.t.shareAsImage,
                icon: const Icon(Icons.share_outlined),
                onPressed: () =>
                    showPriceShareSheet(context, board.value![code]!),
              ),
          ],
        ),
        body: board.when(
          loading: () => const SkeletonBlocks(heights: [32, 80, 56, 140]),
          error: (e, _) => Center(
            child: Text(context.t.errorShort, style: TextStyle(color: p.muted)),
          ),
          data: (b) {
            final q = b[code];
            if (q == null) {
              return Center(
                child: Text(
                  context.t.assetNotFound,
                  style: TextStyle(color: p.muted),
                ),
              );
            }
            final big = q.rawEgpPerGram ?? q.rawEgp;
            return ListView(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              children: [
                Text(
                  q.asset.label,
                  style: TextStyle(
                    color: p.text,
                    fontSize: MizanType.s20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: MizanSpacing.x2),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      big == null
                          ? '—'
                          : format.egp(big, decimals: q.asset.displayDecimals),
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.displayLarge
                          ?.copyWith(color: p.gold),
                    ),
                  ),
                ),
                ChangeBadge(changePct: q.changePct, format: format),
                if (q.globalUsd != null)
                  Text(
                    context.t.globalUsdLine(
                      format.number(q.globalUsd!, decimals: 2),
                    ),
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: p.muted, fontSize: MizanType.s14),
                  ),
                if (q.equivalentGramPrice != null)
                  Text(
                    context.t.equivGram(format.egp(q.equivalentGramPrice!)),
                    style: TextStyle(color: p.faint, fontSize: MizanType.s12),
                  ),
                if (!q.hidesTradeLines && q.buyEgp != null) ...[
                  const SizedBox(height: MizanSpacing.x2),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Text(
                        context.t.ifYouBuy(format.egp(q.buyEgp!)),
                        style: TextStyle(
                          color: p.muted,
                          fontSize: MizanType.s14,
                        ),
                      ),
                      const EstimatedTag(),
                    ],
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    children: [
                      Text(
                        context.t.ifYouSellScrap(format.egp(q.sellEgp!)),
                        style: TextStyle(
                          color: p.muted,
                          fontSize: MizanType.s14,
                        ),
                      ),
                      const EstimatedTag(),
                    ],
                  ),
                ],
                const SizedBox(height: MizanSpacing.x4),
                HistoryChart(
                  code: code,
                  supported:
                      q.asset.kind == AssetKind.goldGram ||
                      q.asset.kind == AssetKind.silverGram,
                ),
                if (q.asset.kind == AssetKind.goldGram) const GoldOhlcCard(),
                const SizedBox(height: MizanSpacing.x4),
                StampBadge(
                  stamp: q.stamp,
                  stale: q.stale,
                  capturedAt: q.capturedAt,
                  fxAsOf: q.fxAsOf,
                ),
                const SizedBox(height: MizanSpacing.x4),
                if (q.asset.isMetal)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.gold,
                      foregroundColor: p.onGold,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () =>
                        showAddAlertSheet(context, presetAsset: code),
                    icon: const Icon(Icons.notifications_outlined, size: 20),
                    label: Text(context.t.makeAlert),
                  )
                else
                  Text(
                    context.t.alertsMetalsOnly,
                    style: TextStyle(color: p.muted, fontSize: MizanType.s12),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// فاصل طبيعي للإعلان البيني: فتح صفحة الأصل فعل ذو معنى، والخروج منها هو الفاصل.
class _BreakAd extends ConsumerStatefulWidget {
  const _BreakAd({required this.child});
  final Widget child;

  @override
  ConsumerState<_BreakAd> createState() => _BreakAdState();
}

class _BreakAdState extends ConsumerState<_BreakAd> {
  late final InterstitialController _ads = ref.read(
    interstitialControllerProvider,
  );

  @override
  void initState() {
    super.initState();
    _ads.noteAction();
  }

  @override
  void dispose() {
    unawaited(_ads.maybeShowAtBreak());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
