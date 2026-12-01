import '../home/ingot_illustration.dart';
import 'package:decimal/decimal.dart';
import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../core/clock.dart';
import '../../core/entry_hint.dart';
import '../../core/money/money.dart';
import '../../data/portfolio_db.dart';
import '../../data/portfolio_providers.dart';
import '../../data/settings.dart';
import '../../data/pricing_service.dart';
import '../../engines/portfolio_engine.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_segmented.dart';
import '../widgets/mizan_widgets.dart';
import 'wallet_goals_sales.dart';
import '../../data/sync_providers.dart';
import 'unresolved_sales_banner.dart';
import 'weekly_summary_card.dart';

const _engine = PortfolioEngine();

/// أصول الكتالوج المسموح بها في نموذج القطعة (7.4): ذهب بالجرام بعياراته وفضة بنقاوتها.
final walletAssets =
    kAssets.where((a) => a.kind == AssetKind.goldGram || a.kind == AssetKind.silverGram).toList();

/// المحفظة بعد الدخول (7.4): إجمالي تقديري، ربح/خسارة، قائمة حيازات، إضافة، حذف ناعم بتراجع.
class WalletHome extends ConsumerWidget {
  const WalletHome({super.key, this.fromWeekly = false});

  final bool fromWeekly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bags = ref.watch(bagsProvider);
    final board = ref.watch(freshBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return RefreshIndicator(
      color: p.gold,
      onRefresh: () async => ref.invalidate(priceBoardProvider),
      child: switch ((bags, board)) {
        (AsyncData(:final value), AsyncData(value: final b)) => _WalletBody(bags: value, board: b, format: format, fromWeekly: fromWeekly),
        (AsyncError(), _) || (_, AsyncError()) => Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.all(MizanSpacing.x4),
                child: Text(tr('مقدرناش نحمّل المحفظة أو الأسعار دلوقتي.', 'Couldn\'t load the wallet or prices right now.'),
                    textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
              ),
              TextButton(
              onPressed: () {
                ref.invalidate(bagsProvider);
                ref.invalidate(priceBoardProvider);
              },
              child: Text(tr('حاول تاني', 'Try again')),
            ),
            ]),
          ),
        _ => const SkeletonBlocks(heights: [110, 220, 72, 72]),
      },
    );
  }
}

enum _Sort { newest, value, weight }

class _WalletBody extends ConsumerStatefulWidget {
  const _WalletBody({required this.bags, required this.board, required this.format, this.fromWeekly = false});

  final List<Bag> bags;
  final PriceBoard board;
  final MizanFormat format;
  final bool fromWeekly;

  @override
  ConsumerState<_WalletBody> createState() => _WalletBodyState();
}

class _WalletBodyState extends ConsumerState<_WalletBody> {
  _Sort _sort = _Sort.newest;

  List<Bag> get bags => widget.bags;
  PriceBoard get board => widget.board;
  MizanFormat get format => widget.format;

  Decimal? _estValue(Bag b) {
    final q = board[b.assetCode];
    final sell = q?.sellEgp ?? q?.rawEgpPerGram;
    if (sell == null) return null;
    return _engine.estimatedValue(grams: b.weightGrams, scrapSellEgpPerGram: sell);
  }

  Widget _buildDonut() {
    // النِّسب من القيم التقديرية ذات الأسعار الصالحة فقط.
    final byAsset = <String, Decimal>{};
    var sum = Decimal.zero;
    for (final b in bags) {
      final v = _estValue(b);
      if (v == null) continue;
      byAsset[b.assetCode] = (byAsset[b.assetCode] ?? Decimal.zero) + v;
      sum += v;
    }
    if (byAsset.isEmpty || sum == Decimal.zero) return const SizedBox.shrink();
    final shares = [
      for (final e in byAsset.entries)
        (kAssetByCode[e.key]?.label ?? e.key,
         (e.value / sum).toDecimal(scaleOnInfinitePrecision: 28)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return WalletDonut(shares: shares, format: format);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;

    if (bags.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(MizanSpacing.x4),
        children: [
          const UnresolvedSalesBanner(),
          const SizedBox(height: 104),
          // عملة ذهبية مُصيَّرة محليًا بدل الأيقونة (زخرفة فقط؛ تُخفى عند تكبير الخط فوق ×1.3).
          Center(
            child: MizanCoinsMark(
              size: 96,
              asset: 'assets/3d/coin1.png',
              fallback: Icon(Icons.account_balance_wallet_outlined, size: 56, color: p.faint),
            ),
          ),
          const SizedBox(height: 12),
          Center(child: Text(tr('محفظتك فاضية لسه', 'Your wallet is empty'), style: TextStyle(color: p.text, fontSize: MizanType.s16))),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: p.onGold),
              onPressed: () => showAddBagSheet(context),
              icon: const Icon(Icons.add, size: 20),
              label: Text(tr('أضف أول قطعة', 'Add your first piece')),
            ),
          ),
        ],
      );
    }

    final sorted = [...bags];
    final vals = <String, Decimal?>{};
    for (final b in bags) {
      vals[b.id] = _estValue(b);
    }
    switch (_sort) {
      case _Sort.newest:
        sorted.sort((a, b) => b.boughtAt.compareTo(a.boughtAt));
      case _Sort.value:
        sorted.sort((a, b) => (vals[b.id] ?? Decimal.zero).compareTo(vals[a.id] ?? Decimal.zero));
      case _Sort.weight:
        sorted.sort((a, b) => b.weightGrams.compareTo(a.weightGrams));
    }

    // الإجمالي: فقط القطع ذات سعر البيع الصالح؛ الباقي يُوسم ويُستثنى بسطر توضيحي.
    var total = Decimal.zero;
    var totalCost = Decimal.zero;
    var anyCost = false;
    var unpriced = 0;
    final values = vals;
    for (final b in bags) {
      final v = vals[b.id];
      if (v == null) {
        unpriced++;
      } else {
        total += v;
      }
      final cost = _engine.holdingCost(
          grams: b.weightGrams, unitCostEgpPerGram: b.paidEgpPerGram, makingPaidEgp: b.makingPaidEgp);
      totalCost += cost;
      if (cost > Decimal.zero) anyCost = true;
    }
    final pnl = total - totalCost;

    // 19.7: الربح المحقق من المبيعات سطر صغير يميّزه عن ربح الورق.
    final sales = ref.watch(salesProvider).value ?? const <Sale>[];
    var realized = Decimal.zero;
    for (final s0 in sales) {
      realized += s0.realizedProfitEgp;
    }
    final hasRealized = sales.isNotEmpty;
    final unresolvedN = ref.watch(unresolvedSaleConflictsProvider);

    // لقطة يومية للملخص الأسبوعي (19.6): تخزين محلي صادق، بلا تاريخ مُصطنع.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final db = await ref.read(portfolioDbProvider.future);
      db.recordSnapshot(total, stamp: board.stamp.name);
    });

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
      children: [
        const UnresolvedSalesBanner(),
        WeeklySummaryCard(currentTotal: total, forceShow: widget.fromWeekly),
        // hero بارتفاع ثابت وأرقام جدولية (7.4 تشريح)
        MizanCard(
          child: Container(
            constraints: const BoxConstraints(minHeight: 120),
            padding: const EdgeInsets.all(MizanSpacing.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Wrap: عند الخط الكبير ينزل الختم لسطر ثانٍ بدل الفيضان؛ الارتفاع الأدنى 120 كما كان.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(tr('قيمة محفظتك لو بعت كسر', 'Wallet value if you sell as scrap'),
                              style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                        ),
                        const SizedBox(width: 8),
                        const EstimatedTag(),
                      ],
                    ),
                    StampBadge(stamp: board.stamp, capturedAt: board.capturedAt, fxAsOf: board.fxAsOf),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      format.egp(total),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: MizanType.heroPrice,
                        height: 1,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (anyCost) ...[
          const SizedBox(height: MizanSpacing.x3),
          MizanCard(
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Builder(builder: (context) {
                // خط كبير: عمودان متجاوران يتلاصق رقماهما، فنكدّسهما بفاصل واضح.
                final large = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
                final cost = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('التكلفة الكلية', 'Total cost'), style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(format.egp(totalCost),
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                        ),
                      ],
                    );
                final profit = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr('الربح/الخسارة', 'Profit / loss'), style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '${ltrIsolate('${pnl >= Decimal.zero ? '+' : ''}${format.egp(pnl)}')}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              color: pnl >= Decimal.zero ? p.up : p.down,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ],
                    );
                if (large) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [cost, Divider(color: p.hairline, height: MizanSpacing.x4), profit],
                  );
                }
                return Row(children: [Expanded(child: cost), Expanded(child: profit)]);
              }),
            ),
          ),
          if (hasRealized)
            Padding(
              padding: const EdgeInsets.only(top: MizanSpacing.x2, right: MizanSpacing.x2),
              child: Text(
                tr('ربح محقق من مبيعات: ${ltrIsolate('${realized >= Decimal.zero ? '+' : ''}${format.egp(realized)}')} — غير الربح الورقي فوق', 'Realised profit from sales: ${ltrIsolate('${realized >= Decimal.zero ? '+' : ''}${format.egp(realized)}')}, separate from the paper profit above') +
                '${unresolvedN > 0 ? tr('. مش شامل $unresolvedN ${unresolvedN == 1 ? 'بيع' : 'مبيعات'} اتشالت من الدفتر لحد ما تتحسم.', '. Excludes $unresolvedN ${unresolvedN == 1 ? 'sale' : 'sales'} removed from the ledger until resolved.') : ''}',
                style: TextStyle(color: p.muted, fontSize: MizanType.s12),
              ),
            ),
        ],
        const SizedBox(height: MizanSpacing.x3),
        Center(child: _buildDonut()),
        if (unpriced > 0) ...[
          const SizedBox(height: MizanSpacing.x2),
          Text(
            unpriced == 1
                ? tr('قطعة واحدة مش محسوبة لأن سعرها واقف', 'One piece isn\'t counted because its price is stale')
                : tr('$unpriced قطع مش محسوبة لأن أسعارها واقفة', '$unpriced pieces not counted because their prices are stale'),
            style: TextStyle(color: p.faint, fontSize: MizanType.s12),
          ),
        ],
        const SizedBox(height: MizanSpacing.x3),
        MizanSegmented<_Sort>(
          options: const [_Sort.newest, _Sort.value, _Sort.weight],
          labels: [tr('بالأحدث', 'Newest'), tr('بالقيمة', 'By value'), tr('بالوزن', 'By weight')],
          selected: _sort,
          onChanged: (v) => setState(() => _sort = v),
        ),
        const SizedBox(height: MizanSpacing.x2),
        GoalsSection(bags: bags),
        const SizedBox(height: MizanSpacing.x2),
        MizanCard(
          child: Column(
            children: [
              for (var i = 0; i < sorted.length; i++) ...[
                if (i > 0) Divider(color: p.hairline, height: 1),
                _HoldingRow(bag: sorted[i], value: values[sorted[i].id], format: format),
              ],
            ],
          ),
        ),
        const SizedBox(height: MizanSpacing.x3),
        Center(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: p.onGold),
            onPressed: () => showAddBagSheet(context),
            icon: const Icon(Icons.add, size: 20),
            label: Text(tr('أضف قطعة', 'Add a piece')),
          ),
        ),
        const SizedBox(height: MizanSpacing.x3),
        const SalesSection(),
      ],
    );
  }
}

class _HoldingRow extends ConsumerWidget {
  const _HoldingRow({required this.bag, required this.value, required this.format});

  final Bag bag;
  final Decimal? value;
  final MizanFormat format;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final asset = kAssetByCode[bag.assetCode];
    // ربح/خسارة القطعة من قيمتها التقديرية الفعلية فقط؛ بلا سعر صالح لا يُعرض رقم.
    final pnl = value == null
        ? null
        : _engine.pnl(
            estimatedValue: value!,
            cost: _engine.holdingCost(
                grams: bag.weightGrams, unitCostEgpPerGram: bag.paidEgpPerGram, makingPaidEgp: bag.makingPaidEgp));
    return InkWell(
      onLongPress: () => _actions(context, ref),
      onTap: () => _details(context, ref),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Builder(builder: (context) {
          // خط كبير: الاسم والتفاصيل بعرض كامل والقيمة تحتهما بدل عمود ضيق بجوار القيمة.
          final large = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
          final info = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(asset?.label ?? bag.assetCode, style: TextStyle(color: p.text, fontSize: MizanType.s14)),
              Text(
                tr('${format.number(bag.weightGrams, decimals: 2)} جم · اشتريتها بـ ${format.egp(bag.paidEgpPerGram)} للجرام', '${format.number(bag.weightGrams, decimals: 2)} g · bought at ${format.egp(bag.paidEgpPerGram)} per gram'),
                style: TextStyle(color: p.faint, fontSize: MizanType.s12),
              ),
              if (pnl != null)
                Text(
                  tr('ربح/خسارة تقديرية: ${ltrIsolate('${pnl >= Decimal.zero ? '+' : ''}${format.egp(pnl)}')}', 'Estimated profit/loss: ${ltrIsolate('${pnl >= Decimal.zero ? '+' : ''}${format.egp(pnl)}')}'),
                  style: TextStyle(color: pnl >= Decimal.zero ? p.up : p.down, fontSize: MizanType.s12),
                ),
            ],
          );
          final price = value != null
              ? Text(
                  format.egp(value!),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                    color: p.text,
                    fontSize: MizanType.s16,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                )
              : Text('—', style: TextStyle(color: p.faint));
          if (large) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: MizanSpacing.x1),
                Align(alignment: AlignmentDirectional.centerStart, child: FittedBox(fit: BoxFit.scaleDown, child: price)),
              ],
            );
          }
          return Row(children: [Expanded(child: info), price]);
        }),
      ),
    );
  }

  /// تفاصيل القطعة الكاملة + ربحها/خسارتها + زر تعديل (7.4 تفاعلات).
  Future<void> _details(BuildContext context, WidgetRef ref) async {
    final p = context.palette;
    final board = ref.read(freshBoardProvider).value;
    final quote = board?[bag.assetCode];
    final sell = quote?.sellEgp ?? quote?.rawEgpPerGram;
    final cost = _engine.holdingCost(
        grams: bag.weightGrams, unitCostEgpPerGram: bag.paidEgpPerGram, makingPaidEgp: bag.makingPaidEgp);
    final est = sell == null ? null : _engine.estimatedValue(grams: bag.weightGrams, scrapSellEgpPerGram: sell);
    final pnl = est == null ? null : _engine.pnl(estimatedValue: est, cost: cost);
    final asset = kAssetByCode[bag.assetCode];
    await showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(MizanSpacing.x4),
          // ×2: المحتوى يتمرّر بدل الفيض أسفل الشاشة (12.4)
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(asset?.label ?? bag.assetCode,
                  style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: MizanSpacing.x3),
              _detailRow(p, tr('الوزن', 'Weight'), '${format.number(bag.weightGrams, decimals: 2)} ${tr('جم', 'g')}'),
              _detailRow(p, tr('سعر شراء الجرام', 'Buy price per gram'), format.egp(bag.paidEgpPerGram)),
              if (bag.makingPaidEgp > Decimal.zero) _detailRow(p, tr('المصنعية المدفوعة', 'Making charge paid'), format.egp(bag.makingPaidEgp)),
              _detailRow(p, tr('الخالص', 'Pure weight'), '${format.number(bag.pureGrams, decimals: 2)} ${tr('جم', 'g')}'),
              _detailRow(p, tr('التكلفة', 'Cost'), format.egp(cost)),
              _detailRow(p, tr('القيمة التقديرية دلوقتي', 'Estimated value now'), est == null ? '—' : format.egp(est)),
              if (pnl != null)
                _detailRow(p, tr('الربح/الخسارة', 'Profit / loss'), '${ltrIsolate('${pnl >= Decimal.zero ? '+' : ''}${format.egp(pnl)}')}',
                    color: pnl >= Decimal.zero ? p.up : p.down),
              if (bag.note.isNotEmpty) _detailRow(p, tr('ملاحظة', 'Note'), bag.note),
              const SizedBox(height: MizanSpacing.x3),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: p.onGold),
                onPressed: () {
                  Navigator.of(ctx).pop();
                  showAddBagSheet(context, existing: bag);
                },
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: Text(tr('عدّل', 'Edit')),
              ),
            ],
          ),
          ),
        ),
      ),
    );
  }

  Widget _detailRow(MizanPalette p, String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ×2: الجانبان مرنان — الطويل يلتف بدل الفيض (12.4)
            Flexible(
              child: Text(label, style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
            ),
            const SizedBox(width: MizanSpacing.x2),
            Flexible(
              child: Text(value,
                  textAlign: TextAlign.end,
                  style: TextStyle(color: color ?? p.text, fontSize: MizanType.s14)),
            ),
          ],
        ),
      );

  Future<void> _actions(BuildContext context, WidgetRef ref) async {
    final p = context.palette;
    await showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.edit_outlined, color: p.gold),
              title: Text(tr('عدّل', 'Edit')),
              onTap: () {
                Navigator.of(ctx).pop();
                showAddBagSheet(context, existing: bag);
              },
            ),
            ListTile(
              leading: Icon(Icons.sell_outlined, color: p.gold),
              title: Text(tr('سجّل بيع', 'Record a sale')),
              onTap: () {
                Navigator.of(ctx).pop();
                showSaleSheet(context, bag);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: p.down),
              title: Text(tr('امسح', 'Delete')),
              onTap: () {
                Navigator.of(ctx).pop();
                _confirmDelete(context, ref);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('متأكد تمسح القطعة دي؟', 'Delete this piece?')),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text(tr('لأ', 'No'))),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: Text(tr('امسح', 'Delete'))),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    // الإشعار يعيش بعد زوال الصف: نلتقط المتحكم قبل الحذف فلا يُستعمل ref بعد فك الودجت.
    final notifier = ref.read(bagsProvider.notifier);
    Bag? removed;
    try {
      removed = await notifier.remove(bag.id);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('مقدرناش نمسح، حاول تاني', 'Couldn\'t delete, try again'))));
      }
      return;
    }
    if (removed == null || !context.mounted) return;
    final restoreBag = removed;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: Text(tr('اتمسحت', 'Deleted')),
        action: SnackBarAction(
          label: tr('تراجع', 'Undo'),
          onPressed: () => notifier.restore(restoreBag),
        ),
      ),
    );
  }
}

/// نموذج إضافة/تعديل قطعة (7.4 حقلًا بحقل) ببواباته ورسائله المصرية.
Future<void> showAddBagSheet(BuildContext context, {Bag? existing}) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _AddBagSheet(existing: existing),
    ),
  );
}

class _AddBagSheet extends ConsumerStatefulWidget {
  const _AddBagSheet({this.existing});

  final Bag? existing;

  @override
  ConsumerState<_AddBagSheet> createState() => _AddBagSheetState();
}

class _AddBagSheetState extends ConsumerState<_AddBagSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _weight =
      TextEditingController(text: widget.existing?.weightGrams.toString() ?? '');
  late final TextEditingController _paid =
      TextEditingController(text: widget.existing?.paidEgpPerGram.toString() ?? '');
  late final TextEditingController _making = TextEditingController(
      text: widget.existing == null || widget.existing!.makingPaidEgp == Decimal.zero
          ? ''
          : widget.existing!.makingPaidEgp.toString());
  late final TextEditingController _note = TextEditingController(text: widget.existing?.note ?? '');
  late String _asset = widget.existing?.assetCode ?? walletAssets.first.code;
  late DateTime _boughtAt = widget.existing?.boughtAt.toLocal() ?? mizanNow().toLocal();
  bool _saving = false;
  bool _failed = false;

  Future<void> _pickDate() async {
    final now = mizanNow();
    final picked = await showDatePicker(
      context: context,
      initialDate: _boughtAt.isAfter(now) ? now : _boughtAt,
      firstDate: DateTime(2000),
      lastDate: now, // «التاريخ لسه مجاش»: لا مستقبل (7.4)
    );
    if (picked != null) setState(() => _boughtAt = picked);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.existing == null ? tr('أضف قطعة', 'Add a piece') : tr('عدّل القطعة', 'Edit piece'),
                  style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: MizanSpacing.x3),
              DropdownButtonFormField<String>(
                // ×2: النص المختار يتمدد بدل فيض الصف الداخلي (12.4)
                isExpanded: true,
                initialValue: _asset,
                decoration: InputDecoration(labelText: tr('نوع القطعة', 'Piece type')),
                items: [
                  for (final a in walletAssets) DropdownMenuItem(value: a.code, child: Text(a.label)),
                ],
                onChanged: (v) => setState(() => _asset = v ?? _asset),
                validator: (v) => v == null ? tr('اختار نوع القطعة', 'Choose the piece type') : null,
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('الوزن بالجرام', 'Weight in grams')),
                validator: (v) =>
                    ambiguousCommaError(v ?? '') ??
                    (parseGreaterThanZero(v ?? '', max: Decimal.fromInt(100000), maxScale: 6) == null
                        ? tr('الوزن لازم يكون أكبر من صفر', 'Weight must be greater than zero')
                        : null),
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _paid,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('سعر الجرام عند الشراء', 'Price per gram at purchase')),
                validator: (v) => ambiguousCommaError(v ?? '') ?? (parseGreaterThanZero(v ?? '', max: kMaxMoneyInput, maxScale: 6) == null ? tr('سعر الشراء مش مظبوط', 'Invalid purchase price') : null),
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _making,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('المصنعية المدفوعة (اختياري)', 'Making paid'), helperText: UiLang.english ? 'Optional' : null),
                validator: (v) {
                  final s = (v ?? '').trim();
                  if (s.isEmpty) return null;
                  return ambiguousCommaError(s) ?? (parsePositiveDecimal(s, max: kMaxMoneyInput, maxScale: 6) == null && s != '0' ? tr('المصنعية مش مظبوطة', 'Invalid making charge') : null);
                },
              ),
              const SizedBox(height: MizanSpacing.x2),
              InkWell(
                onTap: _pickDate,
                borderRadius: BorderRadius.circular(MizanRadii.md),
                child: InputDecorator(
                  decoration: InputDecoration(labelText: tr('تاريخ الشراء', 'Purchase date')),
                  child: Text(
                    '${_boughtAt.year}/${_boughtAt.month.toString().padLeft(2, '0')}/${_boughtAt.day.toString().padLeft(2, '0')}',
                    style: TextStyle(color: p.text),
                  ),
                ),
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _note,
                maxLength: 140,
                decoration: InputDecoration(labelText: tr('ملاحظة (اختياري)', 'Note (optional)')),
              ),
              const SizedBox(height: MizanSpacing.x3),
              SaveErrorNote(_failed),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.gold,
                  foregroundColor: p.onGold,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? tr('بيتم الحفظ...', 'Saving...') : tr('احفظ', 'Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final existing = widget.existing;
      final bag = Bag(
        id: existing?.id ?? 'bag-${DateTime.now().microsecondsSinceEpoch}',
        assetCode: _asset,
        weightGrams: parseGreaterThanZero(_weight.text, max: Decimal.fromInt(100000), maxScale: 6)!,
        paidEgpPerGram: parseGreaterThanZero(_paid.text, max: kMaxMoneyInput, maxScale: 6)!,
        makingPaidEgp: _making.text.trim().isEmpty
            ? Decimal.zero
            : parsePositiveDecimal(_making.text, max: kMaxMoneyInput, maxScale: 6) ?? Decimal.zero,
        boughtAt: _boughtAt.toUtc(),
        note: _note.text.trim(),
      );
      await ref.read(bagsProvider.notifier).upsert(bag);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

/// توزيع المحفظة على الأصول (7.4 بند 3): دونت عند أصلين فأكثر + بديل نصي بنفس النسب للوصول.
class WalletDonut extends StatelessWidget {
  const WalletDonut({super.key, required this.shares, required this.format});

  /// (اسم الأصل، نصيبه العشري من الإجمالي).
  final List<(String, Decimal)> shares;
  final MizanFormat format;

  static const _colors = [
    Color(0xFFD4A93C),
    Color(0xFF9CA3AF),
    Color(0xFF6B8F71),
    Color(0xFF7A6C9F),
    Color(0xFF8F6B6B),
  ];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (shares.length == 1) {
      return Text(tr('كل محفظتك في ${shares.single.$1}', 'All your wallet is in ${shares.single.$1}'), style: TextStyle(color: p.muted, fontSize: MizanType.s14));
    }
    return Column(
      children: [
        Semantics(
          label: tr('توزيع المحفظة: ${shares.map((s) => '${s.$1} ${format.number(s.$2 * Decimal.fromInt(100), decimals: 1)} بالمية').join('، ')}', 'Portfolio split: ${shares.map((s) => '${s.$1} ${format.number(s.$2 * Decimal.fromInt(100), decimals: 1)}%').join(', ')}'),
          child: SizedBox(
            height: 140,
            width: 140,
            child: CustomPaint(painter: _DonutPainter(shares.map((s) => s.$2).toList(), _colors)),
          ),
        ),
        const SizedBox(height: MizanSpacing.x2),
        for (var i = 0; i < shares.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, size: 10, color: _colors[i % _colors.length]),
                const SizedBox(width: 6),
                // Flexible: عند خط 2x / 320px يلتف سطر الدليل بدل تجاوز الصف (إثبات الحدود 148)
                Flexible(
                  child: Text(
                    '${shares[i].$1}: ${format.number(shares[i].$2 * Decimal.fromInt(100), decimals: 1)}%',
                    style: TextStyle(color: p.muted, fontSize: MizanType.s12),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.shares, this.colors);

  final List<Decimal> shares;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    // الجدار المبثوق (wall) يمتد أسفل الحلقة: نُصغّر الحلقة ونرفع مركزها كي
    // يبقى الجدار كله داخل صندوق الرسم ولا يلامس ما تحته (مفتاح الألوان).
    const wall = 6.0;
    final half = size.width / 2;
    final radius = (half - wall / 2) / 1.17;
    final center = size.center(Offset.zero).translate(0, -wall / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    var start = -3.14159 / 2;
    const gap = 0.02;
    // جدار مبثوق: نسخة أغمق مزاحة للأسفل خلف الحلقة تعطي سُمكًا حقيقيًا.
    {
      var st = -3.14159 / 2;
      for (var i = 0; i < shares.length; i++) {
        final sw = shares[i].toDouble() * 6.28318;
        if (sw <= 0) continue;
        final c = colors[i % colors.length];
        final hsl = HSLColor.fromColor(c);
        for (var dy = wall; dy >= 1; dy -= 1) {
          canvas.drawArc(
            rect.shift(Offset(0, dy)),
            st + gap,
            (sw - gap).clamp(0.0, 6.28318),
            false,
            Paint()
              ..color = hsl.withLightness((hsl.lightness * 0.45).clamp(0.0, 1.0)).toColor()
              ..style = PaintingStyle.stroke
              ..strokeWidth = radius * 0.34,
          );
        }
        st += sw;
      }
    }
    for (var i = 0; i < shares.length; i++) {
      final sweep = shares[i].toDouble() * 6.28318;
      if (sweep <= 0) continue;
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.34;
      final arc = (sweep - gap).clamp(0.0, 6.28318);
      // ظل ساقط تحت القطعة لعمق الحلقة.
      canvas.drawArc(
        rect.shift(const Offset(0, 3)),
        start + gap,
        arc,
        false,
        Paint()
          ..color = const Color(0xFF000000).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = radius * 0.34
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
      canvas.drawArc(rect, start + gap, arc, false, paint);
      start += sweep;
    }
    // تظليل أنبوبي: حواف أغمق ووسط أفتح فوق الحلقة كلها فيبدو مجسمًا.
    final outer = radius * 1.17;
    final inner = radius * 0.83;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.34
        ..shader = RadialGradient(
          colors: const [Color(0x40000000), Color(0x2EFFFFFF), Color(0x55000000)],
          stops: [inner / outer, radius / outer, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: outer)),
    );
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.shares != shares;
}
