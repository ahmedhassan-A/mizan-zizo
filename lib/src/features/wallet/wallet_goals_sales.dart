import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/clock.dart';
import '../../core/format/numfmt.dart';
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
          label: Text('حدد هدفك', style: TextStyle(color: p.muted)),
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
    final assetName = goal.assetCode == null ? null : kAssetByCode[goal.assetCode!]?.nameAr;
    final title = goal.name.isNotEmpty
        ? goal.name
        : assetName != null
            ? 'هدف $assetName'
            : goal.metal == 'GOLD'
                ? 'هدف دهب'
                : 'هدف فضة';

    return Card(
      child: InkWell(
        onTap: () => showGoalSheet(context, existing: goal),
        child: Padding(
          padding: const EdgeInsets.all(MizanSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.flag_outlined, size: 18, color: p.gold),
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
                child: LinearProgressIndicator(
                  value: pct / 100,
                  minHeight: 6,
                  backgroundColor: p.surface2,
                  valueColor: AlwaysStoppedAnimation<Color>(progress.completed ? p.up : p.gold),
                ),
              ),
              const SizedBox(height: MizanSpacing.x2),
              Text(
                currentGrams == Decimal.zero
                    ? 'لسه مضفتش قطعة ${assetName ?? (goal.metal == 'GOLD' ? 'دهب' : 'فضة')} — الهدف ${format.number(goal.targetGrams, decimals: 2)} جم'
                    : progress.completed
                    ? 'وصلت لهدفك — ${format.number(goal.targetGrams, decimals: 2)} جم'
                    : 'فاضل ${format.number(progress.remainingGrams, decimals: 2)} جم من ${format.number(goal.targetGrams, decimals: 2)}${assetName == null ? '' : ' ($assetName)'}',
                style: TextStyle(color: p.muted, fontSize: MizanType.s14),
              ),
              if (goal.assetCode == null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'هدف قديم: بيحسب كل ${goal.metal == 'GOLD' ? 'الدهب' : 'الفضة'} بعد تحويله لوزن صافي. اضغط عليه لو عايز تحدد عيار.',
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
            Text(widget.existing == null ? 'حدد هدفك' : 'عدّل الهدف',
                style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: MizanSpacing.x3),
            TextFormField(
              controller: _name,
              style: TextStyle(color: p.text),
              decoration: const InputDecoration(labelText: 'اسم الهدف (اختياري)'),
            ),
            const SizedBox(height: MizanSpacing.x2),
            DropdownButtonFormField<String>(
              key: const Key('goal-asset'),
              initialValue: _choice,
              isExpanded: true,
              dropdownColor: p.surface2,
              items: [
                if (_choice == _legacyGold)
                  const DropdownMenuItem(value: _legacyGold, child: Text('كل الدهب بوزن صافي (هدف قديم)')),
                if (_choice == _legacySilver)
                  const DropdownMenuItem(value: _legacySilver, child: Text('كل الفضة بوزن صافي (هدف قديم)')),
                for (final a in kAssets)
                  DropdownMenuItem(value: a.code, child: Text(a.nameAr)),
              ],
              onChanged: (v) => setState(() => _choice = v!),
              decoration: InputDecoration(
                labelText: 'الأصل',
                helperText: (_choice == _legacyGold || _choice == _legacySilver)
                    ? 'هدف قديم: بيعدّ كل ${_choice == _legacyGold ? 'الدهب' : 'الفضة'} اللي معاك بالوزن الصافي (المكافئ) من كل العيارات مع بعض'
                    : 'الهدف بيعدّ جرامات الأصل ده بس (بوزنها الفعلي)',
                helperMaxLines: 3,
              ),
            ),
            const SizedBox(height: MizanSpacing.x2),
            TextFormField(
              controller: _target,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: const InputDecoration(label: Text('الوزن المستهدف بالجرام', maxLines: 2)),
              validator: (v) {
                final d = Decimal.tryParse(v ?? '');
                if (d == null || d <= Decimal.zero) return 'اكتب وزنًا أكبر من صفر';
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
                child: Text(_saving ? 'بيحفظ…' : 'احفظ الهدف'),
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
                        content: const Text('اتمسح الهدف'),
                        action: SnackBarAction(
                          label: 'تراجع',
                          onPressed: () => notifier.restore(gone),
                        ),
                        duration: const Duration(seconds: 6),
                      ));
                    }
                  },
                  child: Text('امسح الهدف', style: TextStyle(color: p.down)),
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
            targetGrams: Decimal.parse(_target.text.trim()),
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

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: false,
        iconColor: p.muted,
        collapsedIconColor: p.muted,
        title: Text('عمليات البيع · ${sales.length}',
            style: TextStyle(color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
        children: [
          if (unresolved > 0)
            Padding(
              key: const Key('sales-unresolved-note'),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Text(
                'القائمة دي مش شاملة $unresolved ${unresolved == 1 ? 'بيع' : 'مبيعات'} اتشالت من الدفتر بسبب تعارض لحد ما تتحسم (من «تعارضات المزامنة»).',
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
                Text('${asset?.nameAr ?? sale.assetCode} · ${format.number(sale.soldGrams, decimals: 2)} جم',
                    style: TextStyle(color: p.text, fontSize: MizanType.s14)),
                Text(date, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('صافي ${format.egp(net)}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
              Text(
                '${profit >= Decimal.zero ? '+' : '−'}${format.egp(profit.abs())}',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: profit >= Decimal.zero ? p.up : p.down,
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
            Text('سجّل بيع — ${asset?.nameAr ?? widget.bag.assetCode}',
                style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text('معاك ${format.number(widget.bag.weightGrams, decimals: 2)} جم',
                style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
            const SizedBox(height: MizanSpacing.x3),
            TextFormField(
              controller: _grams,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: const InputDecoration(labelText: 'الكمية المباعة بالجرام'),
              validator: (v) {
                final d = Decimal.tryParse(v ?? '');
                if (d == null || d <= Decimal.zero) return 'اكتب كمية أكبر من صفر';
                if (d > widget.bag.weightGrams) return 'أكبر من اللي معاك';
                return null;
              },
            ),
            const SizedBox(height: MizanSpacing.x2),
            TextFormField(
              controller: _gross,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: const InputDecoration(labelText: 'إجمالي البيع بالجنيه'),
              validator: (v) {
                final d = Decimal.tryParse(v ?? '');
                if (d == null || d < Decimal.zero) return 'اكتب مبلغًا صحيحًا';
                return null;
              },
            ),
            const SizedBox(height: MizanSpacing.x2),
            TextFormField(
              controller: _fees,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(color: p.text),
              decoration: const InputDecoration(labelText: 'رسوم/خصم (اختياري)'),
              validator: (v) {
                if ((v ?? '').trim().isEmpty) return null;
                final d = Decimal.tryParse(v!);
                if (d == null || d < Decimal.zero) return 'اكتب مبلغًا صحيحًا';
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
                child: Text(_saving ? 'بيسجل…' : 'سجّل البيع'),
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
      soldGrams: Decimal.parse(_grams.text.trim()),
      grossEgp: Decimal.parse(_gross.text.trim()),
      feesEgp: _fees.text.trim().isEmpty ? null : Decimal.parse(_fees.text.trim()),
    );
    try {
      await ref.read(salesProvider.notifier).applySale(
          Sale(
            id: 'sale-${DateTime.now().microsecondsSinceEpoch}',
            bagId: b.id,
            assetCode: b.assetCode,
            soldGrams: Decimal.parse(_grams.text.trim()),
            grossEgp: comp.grossEgp,
            feesEgp: comp.feesEgp,
            costBasisEgp: comp.costBasisEgp,
            realizedProfitEgp: comp.realizedProfitEgp,
            soldAt: mizanNow().toUtc(),
          ),
          remainingGrams: comp.closesHolding ? null : comp.remainingGrams,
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
            ? 'اتسجل البيع — ربح محقق ${format.egp(profit)}'
            : 'اتسجل البيع — خسارة محققة ${format.egp(profit.abs())}'),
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
        child: Text('مقدرناش نحفظ التغيير، حاول تاني. بياناتك لسه قدامك ومفيش حاجة اتغيرت.',
            key: const ValueKey('save-error'), style: TextStyle(color: context.palette.down)),
      ),
    );
  }
}
