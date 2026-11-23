import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../data/auth_state.dart';
import '../../data/portfolio_db.dart';
import '../../data/settings.dart';
import '../../data/portfolio_providers.dart';
import '../../data/alerts_providers.dart';
import '../../data/sync_engine.dart';
import '../../data/sync_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

const _tableNames = {
  'bags': 'كيس في المحفظة',
  'goals': 'هدف',
  'alerts': 'تنبيه',
  'sales': 'عملية بيع',
  'zakat_records': 'سجل زكاة',
};

const _fieldNames = {
  'asset_code': 'العيار/الأصل',
  'weight_grams': 'الوزن (جم)',
  'paid_egp_per_gram': 'سعر الشراء للجرام',
  'making_paid_egp': 'المصنعية',
  'bought_at': 'تاريخ الشراء',
  'note': 'ملاحظة',
  'metal': 'المعدن',
  'target_grams': 'الهدف (جم)',
  'name': 'الاسم',
  'kind': 'النوع',
  'direction': 'الاتجاه',
  'threshold_egp': 'حد السعر',
  'change_pct': 'نسبة التغير',
  'basis': 'الأساس',
  'cooldown_min': 'الفاصل (دقيقة)',
  'active': 'مفعّل',
  'sold_grams': 'الجرامات المباعة',
  'gross_egp': 'إجمالي البيع',
  'fees_egp': 'المصاريف',
  'cost_basis_egp': 'تكلفة الشراء',
  'realized_profit_egp': 'الربح المحقق',
  'sold_at': 'تاريخ البيع',
  'bag_id': 'الكيس',
};

const _skip = {'id', 'created_at', 'updated_at', 'owner_id', 'rev', 'last_triggered_at'};

String kindExplanation(String kind) => switch (kind) {
      'both-edited' => 'اتعدّل الصف عندك وعلى جهاز تاني. اعتمدنا نسخة السيرفر وحفظنا نسختك.',
      'first-sync-differs' => 'الصف موجود على السيرفر بمحتوى مختلف. اعتمدنا نسخة السيرفر وحفظنا نسختك.',
      'edited-here-deleted-there' => 'عدّلت الصف هنا واتحذف من جهاز تاني. اتحذف عندك، ونسختك المعدّلة محفوظة.',
      'deleted-here-edited-there' => 'حذفته هنا واتعدّل على جهاز تاني. رجّعنا نسخة السيرفر.',
      'sale-rolled-back' =>
        'سجّلت البيع ده والكيس اتعدّل على جهاز تاني قبل المزامنة. شلنا البيع من عندك عشان الجرامات ماتتحسبش مرتين. بيانات البيع محفوظة هنا زي ما سجلتها. لحد ما تسجّله تاني أو تأكّد إنه مكرر هو مش محسوب في الدفتر ولا في الربح المحقق.',
      'snapshot-differs' => 'السجل ده موجود على السيرفر بمحتوى مختلف. سجلات البيع والزكاة مابتتعدّلش، فسبنا نسختك زي ما هي.',
      _ => 'تعارض اتحسم لصالح السيرفر.',
    };

const _gramFields = {'weight_grams', 'target_grams', 'sold_grams'};
const _egpFields = {
  'paid_egp_per_gram', 'making_paid_egp', 'threshold_egp', 'gross_egp', 'fees_egp', 'cost_basis_egp', 'realized_profit_egp'
};

/// وصف الكيس للعميل بدل المعرّف الداخلي: «ذهب عيار 21، ١٠ جم».
String bagLabel(String? id, Map<String, Bag> bags, MizanFormat fmt) {
  final b = id == null ? null : bags[id];
  if (b == null) return 'كيس غير موجود حاليًا';
  final name = kAssetByCode[b.assetCode]?.nameAr ?? b.assetCode;
  return '$name، ${fmt.number(b.weightGrams)} جم';
}

String _show(String key, Object? v, Map<String, Bag> bags, MizanFormat fmt) {
  if (v == null) return '—';
  if (v is bool) return v ? 'نعم' : 'لا';
  if (key == 'asset_code') return kAssetByCode['$v']?.nameAr ?? '$v';
  if (key == 'bag_id') return bagLabel('$v', bags, fmt);
  if (key == 'metal') return switch ('$v') { 'gold' => 'ذهب', 'silver' => 'فضة', _ => '$v' };
  final t = '$v';
  final d = Decimal.tryParse(t);
  if (d != null && _gramFields.contains(key)) return '${fmt.number(d)} جم';
  if (d != null && _egpFields.contains(key)) return fmt.egpExact(d);
  if (d != null && key == 'change_pct') return '${fmt.number(d)}%';
  if (RegExp(r'^-?\d+\.\d+$').hasMatch(t) && d != null) return fmt.number(d);
  if (RegExp(r'^\d{4}-\d\d-\d\dT').hasMatch(t)) return t.substring(0, 10);
  return t;
}

/// الحقول المختلفة بين النسختين، أو كل حقول النسخة الوحيدة المتاحة.
List<(String, String, String)> conflictRows(SavedConflict c, {Map<String, Bag> bags = const {}, MizanFormat? format}) {
  final fmt = format ?? MizanFormat(MizanNumerals.latn);
  final keys = <String>{...?c.local?.keys, ...?c.remote?.keys}.where((k) => !_skip.contains(k)).toList()..sort();
  final out = <(String, String, String)>[];
  for (final k in keys) {
    final l = _show(k, c.local?[k], bags, fmt);
    final r = _show(k, c.remote?[k], bags, fmt);
    final both = c.local != null && c.remote != null;
    if (both && l == r) continue;
    out.add((_fieldNames[k] ?? k, c.local == null ? '—' : l, c.remote == null ? '—' : r));
  }
  return out;
}

class SyncConflictsScreen extends ConsumerWidget {
  const SyncConflictsScreen({super.key});

  void _refresh(WidgetRef ref) {
    ref
      ..invalidate(conflictsProvider)
      ..invalidate(bagsProvider)
      ..invalidate(goalsProvider)
      ..invalidate(alertRulesProvider);
  }

  /// يشغّل كتابة محلية؛ لو فشلت: رسالة ثابتة بلا تفاصيل خام ولا ادّعاء بنتيجة غير مُتحقَّق منها
  /// (التراجع عن المعاملة لم يُتحقَّق منه هنا)، ولا مزامنة تلقائية ولا نجاح كاذب. يرجع true عند النجاح فقط.
  bool _guard(BuildContext context, void Function() write) {
    try {
      write();
      return true;
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
          content: Text('مقدرناش نكمّل الإجراء ده. راجع حالة التعارض وجرّب تاني.'),
        ));
      }
      return false;
    }
  }

  Future<bool> _confirm(BuildContext context, String title, String body, String yes) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: Text(body, style: const TextStyle(height: 1.7)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ، سيبها')),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _info(BuildContext context, String body) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('مش هنقدر نسجّله دلوقتي'),
          content: Text(body, style: const TextStyle(height: 1.7)),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('تمام'))],
        ),
      );

  String _saleSummary(SavedConflict c, MizanFormat fmt) {
    final l = c.local!;
    final grams = Decimal.tryParse('${l['sold_grams']}');
    final gross = Decimal.tryParse('${l['gross_egp']}');
    final asset = kAssetByCode['${l['asset_code']}']?.nameAr ?? '${l['asset_code']}';
    final date = '${l['sold_at']}'.length >= 10 ? '${l['sold_at']}'.substring(0, 10) : '${l['sold_at']}';
    return '$asset: ${grams == null ? '—' : fmt.number(grams)} جم، إجمالي ${gross == null ? '—' : fmt.egpExact(gross)}، بتاريخ $date (نفس البيانات اللي سجلتها، من غير تغيير).';
  }

  Future<void> _recordSale(BuildContext context, WidgetRef ref, String owner, SavedConflict c, MizanFormat fmt) async {
    final db = await ref.read(portfolioDbProvider.future);
    final check = SyncEngine.checkSaleRecovery(db.connection, owner, c.id);
    if (!context.mounted) return;
    switch (check.status) {
      case SaleRecoveryStatus.ok:
      case SaleRecoveryStatus.possibleDuplicate:
        final dup = check.status == SaleRecoveryStatus.possibleDuplicate;
        final after = check.bagWeight! - check.soldGrams!;
        final body = '${_saleSummary(c, fmt)}\n'
            'رصيد الكيس دلوقتي ${fmt.number(check.bagWeight!)} جم، وهيبقى ${fmt.number(after)} جم بعد تسجيله.'
            '${dup ? '\n\nتنبيه: فيه بيع تاني متسجل بنفس الكيس والجرامات والإجمالي والتاريخ. ممكن يكون نفس البيع اتدخل مرتين. سجّله بس لو ده بيع تاني فعلي.' : ''}';
        final ok = await _confirm(context, dup ? 'ده بيع تاني فعلي؟' : 'تسجّل البيع ده؟', body, dup ? 'أيوه، بيع تاني فعلي' : 'سجّله');
        if (!ok) return;
        if (!context.mounted) return;
        if (!_guard(context, () => SyncEngine.recordRolledBackSale(db.connection, owner, c.id, confirmDistinct: dup))) return;
        _refresh(ref);
        ref.read(syncProvider.notifier).syncNow();
      case SaleRecoveryStatus.bagMissing:
        await _info(context, 'الكيس اللي اتباع منه مش موجود دلوقتي. البيع فاضل محفوظ هنا ومش محسوب، ومحتاج تراجعه بنفسك.');
      case SaleRecoveryStatus.insufficientBalance:
        await _info(context,
            'رصيد الكيس دلوقتي (${check.bagWeight == null ? '—' : fmt.number(check.bagWeight!)} جم) مايكفيش لجرامات البيع (${check.soldGrams == null ? '—' : fmt.number(check.soldGrams!)} جم) أو الأصل مختلف. البيع فاضل محفوظ هنا ومش محسوب لحد ما الرصيد يتظبط.');
      case SaleRecoveryStatus.alreadyRecorded:
      case SaleRecoveryStatus.recorded:
      case SaleRecoveryStatus.notRecoverable:
        await _info(context, 'البيع ده متسجل بالفعل أو اتحسم قبل كده.');
        _refresh(ref);
    }
  }

  Future<void> _declareDuplicate(BuildContext context, WidgetRef ref, String owner, SavedConflict c) async {
    final ok = await _confirm(
      context,
      'ده مكرر مش بيع تاني؟',
      'هتأكّد إن البيع ده نفس بيع متسجل بالفعل ومش عملية تانية. بياناته هتفضل محفوظة هنا، ومش هيتغير الدفتر ولا رصيد الكيس. ماتأكّدش لو ده كان بيع فعلي تاني.',
      'أيوه، مكرر',
    );
    if (!ok) return;
    final db = await ref.read(portfolioDbProvider.future);
    if (!context.mounted) return;
    if (!_guard(context, () => SyncEngine.declareSaleDuplicate(db.connection, owner, c.id))) return;
    _refresh(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final owner = ref.watch(currentOwnerProvider);
    final list = ref.watch(conflictsProvider);
    final fmt = ref.watch(formatProvider);
    final bags = {for (final b in ref.watch(bagsProvider).value ?? const <Bag>[]) b.id: b};
    return Scaffold(
      appBar: AppBar(title: const Text('تعارضات المزامنة')),
      body: list.when(
        loading: () => const SkeletonBlocks(heights: [96, 96]),
        error: (_, _) => const Center(child: Text('ماقدرناش نقرا التعارضات.')),
        data: (items) {
          if (items.isEmpty) {
            return Center(child: Text('مفيش تعارضات.', style: TextStyle(color: p.muted)));
          }
          return ListView(
            padding: const EdgeInsets.all(MizanSpacing.x4),
            children: [
              Text(
                'لما جهازين يعدّلوا نفس الحاجة، السيرفر هو اللي بيحسم. نسختك اللي خسرت مابتتمسحش: بتفضل هنا لحد ما تراجعها.',
                style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
              ),
              const SizedBox(height: MizanSpacing.x3),
              for (final c in items)
                Card(
                  key: Key('conflict-${c.id}'),
                  margin: const EdgeInsets.only(bottom: MizanSpacing.x3),
                  child: Padding(
                    padding: const EdgeInsets.all(MizanSpacing.x3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Expanded(
                              child: Text(_tableNames[c.table] ?? c.table,
                                  style: TextStyle(color: p.text, fontWeight: FontWeight.w700))),
                          if (c.isUnresolvedSale)
                            Text('مش محسوب في الدفتر',
                                key: Key('unresolved-label-${c.id}'),
                                style: TextStyle(color: p.gold, fontSize: MizanType.s12, fontWeight: FontWeight.w700))
                          else if (c.seen)
                            Text(
                                switch (c.resolution) {
                                  'restored-local' => 'رجّعت نسختك',
                                  'sale-re-recorded' => 'اتسجّل في الدفتر',
                                  'sale-declared-duplicate' => 'أكّدت إنه مكرر',
                                  _ => 'تمت المراجعة',
                                },
                                style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                        ]),
                        const SizedBox(height: MizanSpacing.x2),
                        Text(kindExplanation(c.kind),
                            style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7)),
                        const SizedBox(height: MizanSpacing.x2),
                        for (final (label, l, r) in conflictRows(c, bags: bags, format: fmt))
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(label, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                              Row(children: [
                                if (c.local != null)
                                  Expanded(
                                      child: Text('نسختك: $l',
                                          style: TextStyle(color: p.text, fontSize: MizanType.s14))),
                                if (c.remote != null)
                                  Expanded(
                                      child: Text('السيرفر: $r',
                                          style: TextStyle(color: p.text, fontSize: MizanType.s14))),
                              ]),
                            ]),
                          ),
                        if (c.isUnresolvedSale)
                          Wrap(spacing: MizanSpacing.x2, children: [
                            TextButton(
                              key: Key('record-sale-${c.id}'),
                              onPressed: () => _recordSale(context, ref, owner, c, fmt),
                              child: const Text('سجّل البيع ده'),
                            ),
                            TextButton(
                              key: Key('declare-dup-${c.id}'),
                              onPressed: () => _declareDuplicate(context, ref, owner, c),
                              child: const Text('ده مكرر مش بيع تاني'),
                            ),
                            if (!c.seen)
                              TextButton(
                                key: Key('review-${c.id}'),
                                onPressed: () async {
                                  final db = await ref.read(portfolioDbProvider.future);
                                  if (!context.mounted) return;
                                  if (!_guard(context, () => SyncEngine.markConflictReviewed(db.connection, owner, c.id))) return;
                                  _refresh(ref);
                                },
                                child: const Text('شفتها بس، لسه مش محسوبة'),
                              ),
                          ])
                        else if (!c.seen)
                          Row(children: [
                            if (c.canRestore)
                              TextButton(
                                key: Key('restore-${c.id}'),
                                onPressed: () async {
                                  final db = await ref.read(portfolioDbProvider.future);
                                  if (!context.mounted) return;
                                  if (!_guard(context, () => SyncEngine.restoreLocalVersion(db.connection, owner, c.id))) return;
                                  _refresh(ref);
                                  ref.read(syncProvider.notifier).syncNow();
                                },
                                child: const Text('رجّع نسختي'),
                              ),
                            TextButton(
                              key: Key('review-${c.id}'),
                              onPressed: () async {
                                final db = await ref.read(portfolioDbProvider.future);
                                if (!context.mounted) return;
                                if (!_guard(context, () => SyncEngine.markConflictReviewed(db.connection, owner, c.id))) return;
                                _refresh(ref);
                              },
                              child: const Text('تمام، راجعتها'),
                            ),
                          ]),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
