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
        'سجّلت البيع ده والكيس اتعدّل على جهاز تاني قبل المزامنة. شلنا البيع من عندك عشان الجرامات ماتتحسبش مرتين. بيانات البيع محفوظة هنا، ومحتاج تدخّله بإيدك لو لسه صحيح.',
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
        loading: () => const Center(child: CircularProgressIndicator()),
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
                          if (c.seen)
                            Text(c.resolution == 'restored-local' ? 'رجّعت نسختك' : 'تمت المراجعة',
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
                        if (!c.seen)
                          Row(children: [
                            if (c.canRestore)
                              TextButton(
                                key: Key('restore-${c.id}'),
                                onPressed: () async {
                                  final db = await ref.read(portfolioDbProvider.future);
                                  SyncEngine.restoreLocalVersion(db.connection, owner, c.id);
                                  _refresh(ref);
                                  ref.read(syncProvider.notifier).syncNow();
                                },
                                child: const Text('رجّع نسختي'),
                              ),
                            TextButton(
                              key: Key('review-${c.id}'),
                              onPressed: () async {
                                final db = await ref.read(portfolioDbProvider.future);
                                SyncEngine.markConflictReviewed(db.connection, owner, c.id);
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
