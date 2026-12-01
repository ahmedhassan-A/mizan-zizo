import '../home/ingot_illustration.dart';
import '../widgets/mizan_widgets.dart';
import 'package:decimal/decimal.dart';
import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/clock.dart';
import '../../core/format/numfmt.dart';
import '../../core/entry_hint.dart';
import '../../core/money/money.dart';
import '../../data/portfolio_db.dart';
import '../../data/portfolio_providers.dart';
import '../../data/settings.dart';
import '../../data/sync_providers.dart';
import '../../engines/goal_engine.dart';
import '../../engines/sale_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

const _goalEngine = GoalEngine();
const _saleEngine = SaleEngine();

/// مجموع الخالص بالجرام لمعدن معين من الحيازات الحالية.
Decimal pureGramsOfMetal(List<Bag> bags, String metal) {
  var sum = Decimal.zero;
  for (final b in bags) {
    final asset = kAssetByCode[b.assetCode];
    if (asset == null) continue;
    final isGold = asset.kind == AssetKind.goldGram;
    if ((metal == 'GOLD') != isGold) continue;
    sum += b.pureGrams;
  }
  return sum;
}

/// الجرامات الخام لحيازات أصل واحد فقط (الهدف ذو الأصل: لا تحويل بين العيارات).
Decimal rawGramsOfAsset(List<Bag> bags, String assetCode) {
  var sum = Decimal.zero;
  for (final b in bags) {
    if (b.assetCode == assetCode) sum += b.weightGrams;
  }
  return sum;
}

/// المنجَز الحالي للهدف: خام الأصل المحدد، أو (للهدف القديم بلا أصل) خالص المعدن كله.
Decimal goalCurrentGrams(List<Bag> bags, Goal g) =>
    g.assetCode != null ? rawGramsOfAsset(bags, g.assetCode!) : pureGramsOfMetal(bags, g.metal);

/// قسم «هدفي» أعلى قائمة الحيازات (19.3): بطاقة لكل هدف، أو سطر دعوة واحد.
class GoalsSection extends ConsumerWidget {
  const GoalsSection({super.key, required this.bags});

  final List<Bag> bags;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(goalsProvider).value ?? const <Goal>[];
    final format = ref.watch(formatProvider);
    final p = context.palette;

    if (goals.isEmpty) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          onPressed: () => showGoalSheet(context),
          icon: Icon(Icons.flag_outlined, size: 18, color: p.muted),
          label: Text(tr('حدد هدفك', 'Set your goal'), style: TextStyle(color: p.muted)),
        ),
      );
    }

    return Column(
      children: [
        for (final goal in goals) ...[
          _GoalCard(goal: goal, currentGrams: goalCurrentGrams(bags, goal), format: format),
          const SizedBox(height: MizanSpacing.x2),
        ],
      ],
    );
  }
}

class _GoalCard extends ConsumerWidget {
  const _GoalCard({required this.goal, required this.currentGrams, required this.format});

  final Goal goal;
  final Decimal currentGrams;
  final MizanFormat format;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final progress = _goalEngine.progress(targetGrams: goal.targetGrams, currentGrams: currentGrams);
    final pct = progress.progressPct.toDouble();
    final assetName = goal.assetCode == null ? null : kAssetByCode[goal.assetCode!]?.label;
    final title = goal.name.isNotEmpty
        ? goal.name
        : assetName != null
            ? tr('هدف $assetName', 'Goal: $assetName')
            : goal.metal == 'GOLD'
                ? tr('هدف دهب', 'Gold goal')
                : tr('هدف فضة', 'Silver goal');

    return MizanCard(
      child: InkWell(
        onTap: () => showGoalSheet(context, existing: goal),
        child: Padding(
          padding: const EdgeInsets.all(MizanSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Mizan3dIcon(
                    name: 'target',
                    size: 24,
                    fallback: Icon(Icons.flag_outlined, size: 18, color: p.gold),
                    scaledFallback: Icon(Icons.flag_outlined, size: 18, color: p.gold),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(title,
                        style: TextStyle(
                            color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
                  ),
                  Text(
                    '${format.number(progress.progressPct, decimals: 0)}%',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: p.muted, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ],
              ),
              const SizedBox(height: MizanSpacing.x2),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                // تقليل الحركة (12.5): شريط تقدّم ثابت — LinearProgressIndicator
                // يحرّك قيمته 300ms داخليًا ولا يقرأ disableAnimations (قيود الإطار).
                child: MediaQuery.disableAnimationsOf(context)
                    ? Container(
                        height: 6,
                        color: p.surface2,
                        alignment: AlignmentDirectional.centerStart,
                        child: FractionallySizedBox(
                          widthFactor: (pct / 100).clamp(0.0, 1.0),
                          child: Container(color: progress.completed ? p.up : p.gold),
                        ),
                      )
                    : LinearProgressIndicator(
                        value: pct / 100,
                        minHeight: 6,
                        backgroundColor: p.surface2,
                        valueColor: AlwaysStoppedAnimation<Color>(progress.completed ? p.up : p.gold),
                      ),
              ),
              const SizedBox(height: MizanSpacing.x2),
              Text(
                currentGrams == Decimal.zero
                    ? tr('لسه مضفتش قطعة ${assetName ?? (goal.metal == 'GOLD' ? 'دهب' : 'فضة')} — الهدف ${format.number(goal.targetGrams, decimals: 2)} جم', 'No ${assetName ?? (goal.metal == 'GOLD' ? 'gold' : 'silver')} piece added yet. Goal: ${format.number(goal.targetGrams, decimals: 2)} g')
                    : progress.completed
                    ? tr('وصلت لهدفك — ${format.number(goal.targetGrams, decimals: 2)} جم', 'You reached your goal: ${format.number(goal.targetGrams, decimals: 2)} g')
                    : tr('فاضل ${format.number(progress.remainingGrams, decimals: 2)} جم من ${format.number(goal.targetGrams, decimals: 2)}${assetName == null ? '' : ' ($assetName)'}', '${format.number(progress.remainingGrams, decimals: 2)} g left of ${format.number(goal.targetGrams, decimals: 2)}${assetName == null ? '' : ' ($assetName)'}'),
                style: TextStyle(color: p.muted, fontSize: MizanType.s14),
              ),
              if (goal.assetCode == null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    tr('هدف قديم: بيحسب كل ${goal.metal == 'GOLD' ? 'الدهب' : 'الفضة'} بعد تحويله لوزن صافي. اضغط عليه لو عايز تحدد عيار.', 'Legacy goal: counts all ${goal.metal == 'GOLD' ? 'gold' : 'silver'} after converting to pure weight. Tap it to choose a karat.'),
                    key: const Key('legacy-goal-note'),
                    style: TextStyle(color: p.muted, fontSize: MizanType.s14),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// نموذج إنشاء/تعديل هدف (19.3): اسم اختياري، معدن، وزن مستهدف بالجرام.
Future<void> showGoalSheet(BuildContext context, {Goal? existing}) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _GoalSheet(existing: existing),
    ),
  );
}

class _GoalSheet extends ConsumerStatefulWidget {
  const _GoalSheet({this.existing});

  final Goal? existing;

  @override
  ConsumerState<_GoalSheet> createState() => _GoalSheetState();
}

class _GoalSheetState extends ConsumerState<_GoalSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _target =
      TextEditingController(text: widget.existing?.targetGrams.toString() ?? '');
  /// null = هدف قديم على المعدن كله؛ لا يتغير إلا باختيار أصل صريح. الهدف الجديد يبدأ بعيار 21 ظاهرًا ويمكن تغييره.
  static const _legacyGold = 'LEGACY_GOLD';
  static const _legacySilver = 'LEGACY_SILVER';
  late String _choice = widget.existing == null
      ? 'GOLD_21'
      : (widget.existing!.assetCode ?? (widget.existing!.metal == 'GOLD' ? _legacyGold : _legacySilver));
  bool _saving = false;
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(MizanSpacing.x5),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.existing == null ? tr('حدد هدفك', 'Set your goal') : tr('عدّل الهدف', 'Edit goal'),
                style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: MizanSpacing.x3),
            TextFormField(
              controller: _name,
              style: TextStyle(color: p.text),
              decoration: InputDecoration(labelText: tr('اسم الهدف (اختياري)', 'Goal name (optional)')),
            ),
            const SizedBox(height: MizanSpacing.x2),
            DropdownButtonFormField<String>(
              key: const Key('goal-asset'),
              initialValue: _choice,
              isExpanded: true,
              dropdownColor: p.surface2,
              items: [
                if (_choice == _legacyGold)
                  DropdownMenuItem(value: _legacyGold, child: Text(tr('كل الدهب بوزن صافي (هدف قديم)', 'All gold by pure weight (legacy goal)'))),
                if (_choice == _legacySilver)
                  DropdownMenuItem(value: _legacySilver, child: Text(tr('كل الفضة بوزن صافي (هدف قديم)', 'All silver by pure weight (legacy goal)'))),
                for (final a in kAssets)
                  DropdownMenuItem(value: a.code, child: Text(a.label)),
              ],
              onChanged: (v) => setState(() => _choice = v!),
              decoration: InputDecoration(
                labelText: tr('الأصل', 'Asset'),
                helperText: (_choice == _legacyGold || _choice == _legacySilver)
                    ? tr('هدف قديم: بيعدّ كل ${_choice == _legacyGold ? 'الدهب' : 'الفضة'} اللي معاك بالوزن الصافي (المكافئ) من كل العيارات مع بعض', 'Legacy goal: counts all your ${_choice == _legacyGold ? 'gold' : 'silver'} by pure (equivalent) weight across all karats')
                    : tr('الهدف بيعدّ جرامات الأصل ده بس (بوزنها الفعلي)', 'The goal counts only this asset\'s grams (actual weight)'),
                helperMaxLines: 3,
              ),
            ),
            const SizedBox(height: MizanSpacing.x2),
            TextFormField(
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: InputDecoration(label: Text(tr('الوزن المستهدف بالجرام', 'Target weight in grams'), maxLines: 2)),
              validator: (v) {
                final amb = ambiguousCommaError(v ?? '');
                if (amb != null) return amb;
                if (parseGramsInput(v ?? '') == null) return tr('اكتب وزنًا أكبر من صفر', 'Enter a weight greater than zero');
                return null;
              },
            ),
            const SizedBox(height: MizanSpacing.x4),
            SaveErrorNote(_failed),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: p.gold, foregroundColor: p.onGold),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? tr('بيحفظ…', 'Saving…') : tr('احفظ الهدف', 'Save goal')),
              ),
            ),
            if (widget.existing != null)
              Center(
                child: TextButton(
                  onPressed: () async {
                    final notifier = ref.read(goalsProvider.notifier);
                    Goal? removed;
                    try {
                      removed = await notifier.remove(widget.existing!.id);
                    } catch (_) {
                      if (mounted) setState(() => _failed = true);
                      return;
                    }
                    if (context.mounted) Navigator.of(context).pop();
                    final gone = removed;
                    if (gone != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                        content: Text(tr('اتمسح الهدف', 'Goal deleted')),
                        action: SnackBarAction(
                          label: tr('تراجع', 'Undo'),
                          onPressed: () => notifier.restore(gone),
                        ),
                        duration: const Duration(seconds: 6),
                      ));
                    }
                  },
                  child: Text(tr('امسح الهدف', 'Delete goal'), style: TextStyle(color: p.down)),
                ),
              ),
          ],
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
      await ref.read(goalsProvider.notifier).upsert(Goal(
            id: widget.existing?.id ?? 'goal-${DateTime.now().microsecondsSinceEpoch}',
            metal: switch (_choice) {
              _legacyGold => 'GOLD',
              _legacySilver => 'SILVER',
              final c => kAssetByCode[c]!.kind == AssetKind.goldGram ? 'GOLD' : 'SILVER',
            },
            assetCode: (_choice == _legacyGold || _choice == _legacySilver) ? null : _choice,
            targetGrams: parseGramsInput(_target.text)!,
            name: _name.text.trim(),
          ));
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }
}

/// قسم «عمليات البيع» المطوي أسفل المحفظة (19.7): مغلق افتراضيًّا بعنوان وعدد.
class SalesSection extends ConsumerWidget {
  const SalesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sales = ref.watch(salesProvider).value ?? const <Sale>[];
    final format = ref.watch(formatProvider);
    final p = context.palette;
    final unresolved = ref.watch(unresolvedSaleConflictsProvider);
    if (sales.isEmpty) return const SizedBox.shrink();

    return MizanCard(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: false,
        iconColor: p.muted,
        collapsedIconColor: p.muted,
        title: Text(tr('عمليات البيع · ${sales.length}', 'Sales · ${sales.length}'),
            style: TextStyle(color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
        children: [
          if (unresolved > 0)
            Padding(
              key: const Key('sales-unresolved-note'),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Text(
                tr('القائمة دي مش شاملة $unresolved ${unresolved == 1 ? 'بيع' : 'مبيعات'} اتشالت من الدفتر بسبب تعارض لحد ما تتحسم (من «تعارضات المزامنة»).', 'This list excludes $unresolved ${unresolved == 1 ? 'sale' : 'sales'} removed from the ledger due to a conflict until resolved (see Sync conflicts).'),
                style: TextStyle(color: p.gold, fontSize: MizanType.s12, height: 1.6),
              ),
            ),
          for (var i = 0; i < sales.length; i++) ...[
            if (i > 0) Divider(color: p.hairline, height: 1),
            _SaleRow(sale: sales[i], format: format),
          ],
        ],
      ),
    );
  }
}

class _SaleRow extends StatelessWidget {
  const _SaleRow({required this.sale, required this.format});

  final Sale sale;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final asset = kAssetByCode[sale.assetCode];
    final profit = sale.realizedProfitEgp;
    // اتجاه العرض عند دقّة الحقل (عرض فقط): ربح يُقرب إلى صفر يُعرض محايدًا.
    final profitDs = MizanFormat.displaySign(profit, decimals: 0);
    final net = sale.grossEgp - sale.feesEgp;
    final d = sale.soldAt.toLocal();
    final date = '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('${asset?.label ?? sale.assetCode} · ${format.number(sale.soldGrams, decimals: 2)} جم', '${asset?.label ?? sale.assetCode} · ${format.number(sale.soldGrams, decimals: 2)} g'),
                    style: TextStyle(color: p.text, fontSize: MizanType.s14)),
                Text(date, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(tr('صافي ${format.egp(net)}', 'Net ${format.egp(net)}'),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
              Text(
                '${profitDs > 0 ? '+' : profitDs < 0 ? '−' : ''}${format.egp(profit.abs())}',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: profitDs > 0 ? p.up : profitDs < 0 ? p.down : p.faint,
                  fontSize: MizanType.s14,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// نموذج «سجّل بيع» من بطاقة القطعة (19.7): كمية وإجمالي ورسوم، ثم تأكيد بالربح المحقق.
Future<void> showSaleSheet(BuildContext context, Bag bag) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _SaleSheet(bag: bag),
    ),
  );
}

class _SaleSheet extends ConsumerStatefulWidget {
  const _SaleSheet({required this.bag});

  final Bag bag;

  @override
  ConsumerState<_SaleSheet> createState() => _SaleSheetState();
}

class _SaleSheetState extends ConsumerState<_SaleSheet> {
  final _formKey = GlobalKey<FormState>();
  final _grams = TextEditingController();
  final _gross = TextEditingController();
  final _fees = TextEditingController();
  bool _saving = false;
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    final asset = kAssetByCode[widget.bag.assetCode];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(MizanSpacing.x5),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('سجّل بيع — ${asset?.label ?? widget.bag.assetCode}', 'Record a sale: ${asset?.label ?? widget.bag.assetCode}'),
                style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(tr('معاك ${format.number(widget.bag.weightGrams, decimals: 2)} جم', 'You have ${format.number(widget.bag.weightGrams, decimals: 2)} g'),
                style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
            const SizedBox(height: MizanSpacing.x3),
            TextFormField(
              controller: _grams,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: InputDecoration(labelText: tr('الكمية المباعة بالجرام', 'Quantity sold in grams')),
              validator: (v) {
                final amb = ambiguousCommaError(v ?? '');
                if (amb != null) return amb;
                final d = parseGramsInput(v ?? '');
                if (d == null) return tr('اكتب كمية أكبر من صفر', 'Enter a quantity greater than zero');
                if (d > widget.bag.weightGrams) return tr('أكبر من اللي معاك', 'More than you have');
                return null;
              },
            ),
            const SizedBox(height: MizanSpacing.x2),
            TextFormField(
              controller: _gross,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: InputDecoration(labelText: tr('إجمالي البيع بالجنيه', 'Total sale in EGP')),
              validator: (v) {
                final amb = ambiguousCommaError(v ?? '');
                if (amb != null) return amb;
                if (parseMoneyInput(v ?? '') == null) return tr('اكتب مبلغًا صحيحًا', 'Enter a valid amount');
                return null;
              },
            ),
            const SizedBox(height: MizanSpacing.x2),
            TextFormField(
              controller: _fees,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: InputDecoration(labelText: tr('رسوم/خصم (اختياري)', 'Fees/discount (optional)')),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) return null;
                final amb = ambiguousCommaError(v!);
                if (amb != null) return amb;
                if (parseMoneyInput(v) == null) return tr('اكتب مبلغًا صحيحًا', 'Enter a valid amount');
                return null;
              },
            ),
            const SizedBox(height: MizanSpacing.x4),
            SaveErrorNote(_failed),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: p.gold, foregroundColor: p.onGold),
                onPressed: _saving ? null : _save,
                child: Text(_saving ? tr('بيسجل…', 'Recording…') : tr('سجّل البيع', 'Record sale')),
              ),
            ),
          ],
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
    final b = widget.bag;
    final comp = _saleEngine.sell(
      holdingGrams: b.weightGrams,
      unitCostEgpPerGram: b.paidEgpPerGram,
      makingPaidEgp: b.makingPaidEgp,
      soldGrams: parseGramsInput(_grams.text)!,
      grossEgp: parseMoneyInput(_gross.text)!,
      feesEgp: _fees.text.trim().isEmpty ? null : parseMoneyInput(_fees.text)!,
    );
    try {
      await ref.read(salesProvider.notifier).applySale(
          Sale(
            id: 'sale-${DateTime.now().microsecondsSinceEpoch}',
            bagId: b.id,
            assetCode: b.assetCode,
            soldGrams: parseGramsInput(_grams.text)!,
            grossEgp: comp.grossEgp,
            feesEgp: comp.feesEgp,
            costBasisEgp: comp.costBasisEgp,
            realizedProfitEgp: comp.realizedProfitEgp,
            soldAt: mizanNow().toUtc(),
          ),
          remainingGrams: comp.closesHolding ? null : comp.remainingGrams,
          expectedBag: b,
        );
    } catch (_) {
      // المعاملة تتراجع كلها (بيع + قطعة): لا نجاح معروض، المدخلات تبقى، الزر يعود.
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted) {
      Navigator.of(context).pop();
      final profit = comp.realizedProfitEgp;
      final format = ref.read(formatProvider);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(profit >= Decimal.zero
            ? tr('اتسجل البيع — ربح محقق ${format.egp(profit)}', 'Sale recorded. Realised profit ${format.egp(profit)}')
            : tr('اتسجل البيع — خسارة محققة ${format.egp(profit.abs())}', 'Sale recorded. Realised loss ${format.egp(profit.abs())}')),
        duration: const Duration(seconds: 6),
      ));
    }
  }
}

/// رسالة فشل الحفظ داخل الورقة نفسها (الإشعار قد يختفي خلف الورقة المنبثقة).
class SaveErrorNote extends StatelessWidget {
  const SaveErrorNote(this.show, {super.key});
  final bool show;
  @override
  Widget build(BuildContext context) {
    if (!show) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: MizanSpacing.x3),
      child: Semantics(
        liveRegion: true,
        child: Text(tr('مقدرناش نحفظ التغيير، حاول تاني. بياناتك لسه قدامك ومفيش حاجة اتغيرت.', 'Couldn\'t save the change, try again. Your data is still here and nothing changed.'),
            key: const ValueKey('save-error'), style: TextStyle(color: context.palette.down)),
      ),
    );
  }
}
