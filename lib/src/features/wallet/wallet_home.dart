import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../core/money/money.dart';
import '../../data/portfolio_db.dart';
import '../../data/portfolio_providers.dart';
import '../../data/settings.dart';
import '../../data/pricing_service.dart';
import '../../engines/portfolio_engine.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

const _engine = PortfolioEngine();

/// أصول الكتالوج المسموح بها في نموذج القطعة (7.4): ذهب بالجرام بعياراته وفضة بنقاوتها.
final walletAssets =
    kAssets.where((a) => a.kind == AssetKind.goldGram || a.kind == AssetKind.silverGram).toList();

/// المحفظة بعد الدخول (7.4): إجمالي تقديري، ربح/خسارة، قائمة حيازات، إضافة، حذف ناعم بتراجع.
class WalletHome extends ConsumerWidget {
  const WalletHome({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bags = ref.watch(bagsProvider);
    final board = ref.watch(priceBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return RefreshIndicator(
      color: p.gold,
      onRefresh: () async => ref.invalidate(priceBoardProvider),
      child: switch ((bags, board)) {
        (AsyncData(:final value), AsyncData(value: final b)) => _WalletBody(bags: value, board: b, format: format),
        (AsyncError(), _) || (_, AsyncError()) => Center(
            child: TextButton(
              onPressed: () {
                ref.invalidate(bagsProvider);
                ref.invalidate(priceBoardProvider);
              },
              child: const Text('حاول تاني'),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _WalletBody extends ConsumerWidget {
  const _WalletBody({required this.bags, required this.board, required this.format});

  final List<Bag> bags;
  final PriceBoard board;
  final MizanFormat format;

  Decimal? _estValue(Bag b) {
    final q = board[b.assetCode];
    final sell = q?.sellEgp ?? q?.rawEgpPerGram;
    if (sell == null) return null;
    return _engine.estimatedValue(grams: b.weightGrams, scrapSellEgpPerGram: sell);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;

    if (bags.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Icon(Icons.account_balance_wallet_outlined, size: 56, color: p.faint),
          const SizedBox(height: 12),
          Center(child: Text('محفظتك فاضية لسه', style: TextStyle(color: p.text, fontSize: MizanType.s16))),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: const Color(0xFF17140E)),
              onPressed: () => showAddBagSheet(context),
              icon: const Icon(Icons.add, size: 20),
              label: const Text('أضف أول قطعة'),
            ),
          ),
        ],
      );
    }

    // الإجمالي: فقط القطع ذات سعر البيع الصالح؛ الباقي يُوسم ويُستثنى بسطر توضيحي.
    var total = Decimal.zero;
    var totalCost = Decimal.zero;
    var anyCost = false;
    var unpriced = 0;
    final values = <String, Decimal?>{};
    for (final b in bags) {
      final v = _estValue(b);
      values[b.id] = v;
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

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
      children: [
        // hero بارتفاع ثابت وأرقام جدولية (7.4 تشريح)
        Card(
          child: Container(
            height: 120,
            padding: const EdgeInsets.all(MizanSpacing.x4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('قيمة محفظتك لو بعت كسر', style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                    const SizedBox(width: 8),
                    const EstimatedTag(),
                    const Spacer(),
                    StampBadge(stamp: board.stamp, capturedAt: board.capturedAt),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  format.egp(total),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontSize: MizanType.heroPrice,
                    height: 1,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (anyCost) ...[
          const SizedBox(height: MizanSpacing.x3),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('التكلفة الكلية', style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                        Text(format.egp(totalCost),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('الربح/الخسارة', style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                        Text(
                          '${pnl >= Decimal.zero ? '+' : ''}${format.egp(pnl)}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: pnl >= Decimal.zero ? p.up : p.down,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (unpriced > 0) ...[
          const SizedBox(height: MizanSpacing.x2),
          Text(
            unpriced == 1
                ? 'قطعة واحدة مش محسوبة لأن سعرها واقف'
                : '$unpriced قطع مش محسوبة لأن أسعارها واقفة',
            style: TextStyle(color: p.faint, fontSize: MizanType.s12),
          ),
        ],
        const SizedBox(height: MizanSpacing.x3),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < bags.length; i++) ...[
                if (i > 0) Divider(color: p.hairline, height: 1),
                _HoldingRow(bag: bags[i], value: values[bags[i].id], format: format),
              ],
            ],
          ),
        ),
        const SizedBox(height: MizanSpacing.x3),
        Center(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: const Color(0xFF17140E)),
            onPressed: () => showAddBagSheet(context),
            icon: const Icon(Icons.add, size: 20),
            label: const Text('أضف قطعة'),
          ),
        ),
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
    return InkWell(
      onLongPress: () => _actions(context, ref),
      onTap: () => _actions(context, ref),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(asset?.nameAr ?? bag.assetCode, style: TextStyle(color: p.text, fontSize: MizanType.s14)),
                  Text(
                    '${format.number(bag.weightGrams, decimals: 2)} جم · اشتريتها بـ ${format.egp(bag.paidEgpPerGram)} للجرام',
                    style: TextStyle(color: p.faint, fontSize: MizanType.s12),
                  ),
                ],
              ),
            ),
            if (value != null)
              Text(
                format.egp(value!),
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: p.text,
                  fontSize: MizanType.s16,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              )
            else
              Text('—', style: TextStyle(color: p.faint)),
          ],
        ),
      ),
    );
  }

  Future<void> _actions(BuildContext context, WidgetRef ref) async {
    final p = context.palette;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.edit_outlined, color: p.gold),
              title: const Text('عدّل'),
              onTap: () {
                Navigator.of(ctx).pop();
                showAddBagSheet(context, existing: bag);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: p.down),
              title: const Text('امسح'),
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
        title: const Text('متأكد تمسح القطعة دي؟'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('لأ')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('امسح')),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    final removed = await ref.read(bagsProvider.notifier).remove(bag.id);
    if (removed == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 6),
        content: const Text('اتمسحت'),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () => ref.read(bagsProvider.notifier).restore(removed),
        ),
      ),
    );
  }
}

/// نموذج إضافة/تعديل قطعة (7.4 حقلًا بحقل) ببواباته ورسائله المصرية.
Future<void> showAddBagSheet(BuildContext context, {Bag? existing}) {
  return showModalBottomSheet<void>(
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
  bool _saving = false;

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
              Text(widget.existing == null ? 'أضف قطعة' : 'عدّل القطعة',
                  style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: MizanSpacing.x3),
              DropdownButtonFormField<String>(
                initialValue: _asset,
                decoration: const InputDecoration(labelText: 'نوع القطعة'),
                items: [
                  for (final a in walletAssets) DropdownMenuItem(value: a.code, child: Text(a.nameAr)),
                ],
                onChanged: (v) => setState(() => _asset = v ?? _asset),
                validator: (v) => v == null ? 'اختار نوع القطعة' : null,
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'الوزن بالجرام'),
                validator: (v) =>
                    parsePositiveDecimal(v ?? '', max: Decimal.fromInt(100000), maxScale: 6) == null
                        ? 'الوزن لازم يكون أكبر من صفر'
                        : null,
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _paid,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'سعر الجرام عند الشراء'),
                validator: (v) => parsePositiveDecimal(v ?? '', maxScale: 6) == null ? 'سعر الشراء مش مظبوط' : null,
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _making,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'المصنعية المدفوعة (اختياري)'),
                validator: (v) {
                  final s = (v ?? '').trim();
                  if (s.isEmpty) return null;
                  return parsePositiveDecimal(s, maxScale: 6) == null && s != '0' ? 'المصنعية مش مظبوطة' : null;
                },
              ),
              const SizedBox(height: MizanSpacing.x2),
              TextFormField(
                controller: _note,
                maxLength: 140,
                decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
              ),
              const SizedBox(height: MizanSpacing.x3),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.gold,
                  foregroundColor: const Color(0xFF17140E),
                  minimumSize: const Size(0, 44),
                ),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'بيتم الحفظ...' : 'احفظ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final existing = widget.existing;
      final bag = Bag(
        id: existing?.id ?? 'bag-${DateTime.now().microsecondsSinceEpoch}',
        assetCode: _asset,
        weightGrams: parsePositiveDecimal(_weight.text, max: Decimal.fromInt(100000), maxScale: 6)!,
        paidEgpPerGram: parsePositiveDecimal(_paid.text, maxScale: 6)!,
        makingPaidEgp: _making.text.trim().isEmpty
            ? Decimal.zero
            : parsePositiveDecimal(_making.text, maxScale: 6) ?? Decimal.zero,
        boughtAt: existing?.boughtAt ?? DateTime.now().toUtc(),
        note: _note.text.trim(),
      );
      await ref.read(bagsProvider.notifier).upsert(bag);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
