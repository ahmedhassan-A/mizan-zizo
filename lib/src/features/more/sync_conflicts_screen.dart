import 'package:decimal/decimal.dart';
import '../../core/ui_lang.dart';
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

const _tableNamesAr = {
  'bags': 'كيس في المحفظة',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'goals': 'هدف',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'alerts': 'تنبيه',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'sales': 'عملية بيع',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'zakat_records': 'سجل زكاة',  // l10n-ok: Arabic label data; English twin map selected via UiLang
};

const _fieldNamesAr = {
  'asset_code': 'العيار/الأصل',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'weight_grams': 'الوزن (جم)',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'paid_egp_per_gram': 'سعر الشراء للجرام',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'making_paid_egp': 'المصنعية',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'bought_at': 'تاريخ الشراء',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'note': 'ملاحظة',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'metal': 'المعدن',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'target_grams': 'الهدف (جم)',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'name': 'الاسم',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'kind': 'النوع',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'direction': 'الاتجاه',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'threshold_egp': 'حد السعر',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'change_pct': 'نسبة التغير',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'basis': 'الأساس',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'cooldown_min': 'الفاصل (دقيقة)',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'active': 'مفعّل',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'sold_grams': 'الجرامات المباعة',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'gross_egp': 'إجمالي البيع',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'fees_egp': 'المصاريف',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'cost_basis_egp': 'تكلفة الشراء',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'realized_profit_egp': 'الربح المحقق',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'sold_at': 'تاريخ البيع',  // l10n-ok: Arabic label data; English twin map selected via UiLang
  'bag_id': 'الكيس',  // l10n-ok: Arabic label data; English twin map selected via UiLang
};

const _tableNamesEn = {'bags': 'wallet piece','goals': 'goal','alerts': 'alert','sales': 'sale','zakat_records': 'zakat record'};
const _fieldNamesEn = {'asset_code': 'Karat/asset','weight_grams': 'Weight (g)','paid_egp_per_gram': 'Buy price per gram','making_paid_egp': 'Making charge','bought_at': 'Purchase date','note': 'Note','metal': 'Metal','target_grams': 'Target (g)','name': 'Name','kind': 'Type','direction': 'Direction','threshold_egp': 'Price limit','change_pct': 'Change %','basis': 'Basis','cooldown_min': 'Interval (min)','active': 'Active','sold_grams': 'Grams sold','gross_egp': 'Total sale','fees_egp': 'Fees','cost_basis_egp': 'Purchase cost','realized_profit_egp': 'Realised profit','sold_at': 'Sale date','bag_id': 'Piece'};
Map<String, String> get _tableNames => UiLang.english ? _tableNamesEn : _tableNamesAr;
Map<String, String> get _fieldNames => UiLang.english ? _fieldNamesEn : _fieldNamesAr;

const _skip = {'id', 'created_at', 'updated_at', 'owner_id', 'rev', 'last_triggered_at'};

String kindExplanation(String kind) => switch (kind) {
      'both-edited' => tr('اتعدّل الصف عندك وعلى جهاز تاني. اعتمدنا نسخة السيرفر وحفظنا نسختك.', 'The row was edited here and on another device. We kept the server version and saved your version.'),
      'first-sync-differs' => tr('الصف موجود على السيرفر بمحتوى مختلف. اعتمدنا نسخة السيرفر وحفظنا نسختك.', 'The row exists on the server with different content. We kept the server version and saved your version.'),
      'edited-here-deleted-there' => tr('عدّلت الصف هنا واتحذف من جهاز تاني. اتحذف عندك، ونسختك المعدّلة محفوظة.', 'You edited the row here and it was deleted on another device. It was deleted here, and your edited version is saved.'),
      'deleted-here-edited-there' => tr('حذفته هنا واتعدّل على جهاز تاني. رجّعنا نسخة السيرفر.', 'You deleted it here and it was edited on another device. We restored the server version.'),
      'sale-rolled-back' =>
        tr('سجّلت البيع ده والكيس اتعدّل على جهاز تاني قبل المزامنة. شلنا البيع من عندك عشان الجرامات ماتتحسبش مرتين. بيانات البيع محفوظة هنا زي ما سجلتها. لحد ما تسجّله تاني أو تأكّد إنه مكرر هو مش محسوب في الدفتر ولا في الربح المحقق.', 'You recorded this sale and the piece was edited on another device before syncing. We removed the sale from your ledger so the grams are not counted twice. The sale data is kept here as you recorded it. Until you record it again or confirm it is a duplicate, it is not counted in the ledger or in realised profit.'),
      'snapshot-differs' => tr('السجل ده موجود على السيرفر بمحتوى مختلف. سجلات البيع والزكاة مابتتعدّلش، فسبنا نسختك زي ما هي.', 'This record exists on the server with different content. Sale and zakat records are not edited, so we left your version as it is.'),
      _ => tr('تعارض اتحسم لصالح السيرفر.', 'A conflict was resolved in favour of the server.'),
    };

const _gramFields = {'weight_grams', 'target_grams', 'sold_grams'};
const _egpFields = {
  'paid_egp_per_gram', 'making_paid_egp', 'threshold_egp', 'gross_egp', 'fees_egp', 'cost_basis_egp', 'realized_profit_egp'
};

/// وصف الكيس للعميل بدل المعرّف الداخلي: «ذهب عيار 21، ١٠ جم».
String bagLabel(String? id, Map<String, Bag> bags, MizanFormat fmt) {
  final b = id == null ? null : bags[id];
  if (b == null) return tr('كيس غير موجود حاليًا', 'Piece no longer exists');
  final name = kAssetByCode[b.assetCode]?.label ?? b.assetCode;
  return tr('$name، ${fmt.number(b.weightGrams)} جم', '$name, ${fmt.number(b.weightGrams)} g');
}

String _show(String key, Object? v, Map<String, Bag> bags, MizanFormat fmt) {
  if (v == null) return '—';
  if (v is bool) return v ? tr('نعم', 'Yes') : tr('لا', 'No');
  if (key == 'asset_code') return kAssetByCode['$v']?.label ?? '$v';
  if (key == 'bag_id') return bagLabel('$v', bags, fmt);
  if (key == 'metal') return switch ('$v') { 'gold' => tr('ذهب', 'Gold'), 'silver' => tr('فضة', 'Silver'), _ => '$v' };
  // Enum codes stored in the snapshot (alerts_db persists enum .name): bilingual value labels
  // grounded in the alerts UI vocabulary (alerts_home); unknown codes fall back raw.
  if (key == 'kind') return switch ('$v') { 'threshold' => tr('حد السعر', 'Price limit'), 'changePct' => tr('نسبة التغير', 'Change %'), _ => '$v' };
  if (key == 'direction') return switch ('$v') { 'above' => tr('يوصل فوق', 'Goes above'), 'below' => tr('ينزل تحت', 'Drops below'), _ => '$v' };
  if (key == 'basis') return switch ('$v') { 'raw' => tr('خام', 'Raw'), 'buy' => tr('لو هتشتري', 'If you buy'), 'sell' => tr('لو هتبيع كسر', 'If you sell as scrap'), _ => '$v' };
  final t = '$v';
  final d = Decimal.tryParse(t);
  if (d != null && _gramFields.contains(key)) return tr('${fmt.number(d)} جم', '${fmt.number(d)} g');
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
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text(tr('مقدرناش نكمّل الإجراء ده. راجع حالة التعارض وجرّب تاني.', 'We couldn\'t complete this action. Check the conflict state and try again.')),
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
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('لأ، سيبها', 'No, leave it'))),
              TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _info(BuildContext context, String body) => showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('مش هنقدر نسجّله دلوقتي', 'We can\'t record it right now')),
          content: Text(body, style: const TextStyle(height: 1.7)),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('تمام', 'OK')))],
        ),
      );

  String _saleSummary(SavedConflict c, MizanFormat fmt) {
    final l = c.local!;
    final grams = Decimal.tryParse('${l['sold_grams']}');
    final gross = Decimal.tryParse('${l['gross_egp']}');
    final asset = kAssetByCode['${l['asset_code']}']?.label ?? '${l['asset_code']}';
    final date = '${l['sold_at']}'.length >= 10 ? '${l['sold_at']}'.substring(0, 10) : '${l['sold_at']}';
    return tr('$asset: ${grams == null ? '—' : fmt.number(grams)} جم، إجمالي ${gross == null ? '—' : fmt.egpExact(gross)}، بتاريخ $date (نفس البيانات اللي سجلتها، من غير تغيير).', '$asset: ${grams == null ? '—' : fmt.number(grams)} g, total ${gross == null ? '—' : fmt.egpExact(gross)}, dated $date (the same data you recorded, unchanged).');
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
        final body = '${_saleSummary(c, fmt)}\n' +
            tr('رصيد الكيس دلوقتي ${fmt.number(check.bagWeight!)} جم، وهيبقى ${fmt.number(after)} جم بعد تسجيله.',
                'The piece balance now is ${fmt.number(check.bagWeight!)} g, and will be ${fmt.number(after)} g after recording it.') +
            (dup
                ? tr('\n\nتنبيه: فيه بيع تاني متسجل بنفس الكيس والجرامات والإجمالي والتاريخ. ممكن يكون نفس البيع اتدخل مرتين. سجّله بس لو ده بيع تاني فعلي.',
                    '\n\nNote: another sale is recorded with the same piece, grams, total and date. It may be the same sale entered twice. Record it only if it is a real second sale.')
                : '');
        final ok = await _confirm(context, dup ? tr('ده بيع تاني فعلي؟', 'Is this a real second sale?') : tr('تسجّل البيع ده؟', 'Record this sale?'), body, dup ? tr('أيوه، بيع تاني فعلي', 'Yes, a real second sale') : tr('سجّله', 'Record it'));
        if (!ok) return;
        if (!context.mounted) return;
        if (!_guard(context, () => SyncEngine.recordRolledBackSale(db.connection, owner, c.id, confirmDistinct: dup))) return;
        _refresh(ref);
        ref.read(syncProvider.notifier).syncNow();
      case SaleRecoveryStatus.bagMissing:
        await _info(context, tr('الكيس اللي اتباع منه مش موجود دلوقتي. البيع فاضل محفوظ هنا ومش محسوب، ومحتاج تراجعه بنفسك.', 'The piece this was sold from no longer exists. The sale stays saved here and is not counted; you need to review it yourself.'));
      case SaleRecoveryStatus.insufficientBalance:
        await _info(context,
            tr('رصيد الكيس دلوقتي (${check.bagWeight == null ? '—' : fmt.number(check.bagWeight!)} جم) مايكفيش لجرامات البيع (${check.soldGrams == null ? '—' : fmt.number(check.soldGrams!)} جم) أو الأصل مختلف. البيع فاضل محفوظ هنا ومش محسوب لحد ما الرصيد يتظبط.', 'The piece\'s balance now (${check.bagWeight == null ? '—' : fmt.number(check.bagWeight!)} g) is not enough for the sold grams (${check.soldGrams == null ? '—' : fmt.number(check.soldGrams!)} g), or the asset is different. The sale stays saved here and is not counted until the balance is fixed.'));
      case SaleRecoveryStatus.alreadyRecorded:
      case SaleRecoveryStatus.recorded:
      case SaleRecoveryStatus.notRecoverable:
        await _info(context, tr('البيع ده متسجل بالفعل أو اتحسم قبل كده.', 'This sale is already recorded or was settled before.'));
        _refresh(ref);
    }
  }

  Future<void> _declareDuplicate(BuildContext context, WidgetRef ref, String owner, SavedConflict c) async {
    final ok = await _confirm(
      context,
      tr('ده مكرر مش بيع تاني؟', 'Is this a duplicate, not a second sale?'),
      tr('هتأكّد إن البيع ده نفس بيع متسجل بالفعل ومش عملية تانية. بياناته هتفضل محفوظة هنا، ومش هيتغير الدفتر ولا رصيد الكيس. ماتأكّدش لو ده كان بيع فعلي تاني.', 'You will confirm this sale is the same as one already recorded, not another transaction. Its data stays saved here, and the ledger and the piece balance do not change. Do not confirm if this was a real second sale.'),
      tr('أيوه، مكرر', 'Yes, duplicate'),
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
      appBar: AppBar(title: Text(tr('تعارضات المزامنة', 'Sync conflicts'))),
      body: list.when(
        loading: () => const SkeletonBlocks(heights: [96, 96]),
        error: (_, _) => Center(child: Text(tr('ماقدرناش نقرا التعارضات.', 'We couldn\'t read the conflicts.'))),
        data: (items) {
          if (items.isEmpty) {
            return Center(child: Text(tr('مفيش تعارضات.', 'No conflicts.'), style: TextStyle(color: p.muted)));
          }
          return ListView(
            padding: const EdgeInsets.all(MizanSpacing.x4),
            children: [
              Text(
                tr('لما جهازين يعدّلوا نفس الحاجة، السيرفر هو اللي بيحسم. نسختك اللي خسرت مابتتمسحش: بتفضل هنا لحد ما تراجعها.', 'When two devices edit the same thing, the server decides. The version of yours that lost is not deleted: it stays here until you review it.'),
                style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
              ),
              const SizedBox(height: MizanSpacing.x3),
              for (final c in items)
                MizanCard(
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
                            Text(tr('مش محسوب في الدفتر', 'Not counted in the ledger'),
                                key: Key('unresolved-label-${c.id}'),
                                style: TextStyle(color: p.gold, fontSize: MizanType.s12, fontWeight: FontWeight.w700))
                          else if (c.seen)
                            Text(
                                switch (c.resolution) {
                                  'restored-local' => tr('رجّعت نسختك', 'You restored your version'),
                                  'sale-re-recorded' => tr('اتسجّل في الدفتر', 'Recorded in the ledger'),
                                  'sale-declared-duplicate' => tr('أكّدت إنه مكرر', 'You confirmed it is a duplicate'),
                                  _ => tr('تمت المراجعة', 'Reviewed'),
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
                                      child: Text(tr('نسختك: $l', 'Your version: $l'),
                                          style: TextStyle(color: p.text, fontSize: MizanType.s14))),
                                if (c.remote != null)
                                  Expanded(
                                      child: Text(tr('السيرفر: $r', 'Server: $r'),
                                          style: TextStyle(color: p.text, fontSize: MizanType.s14))),
                              ]),
                            ]),
                          ),
                        if (c.isUnresolvedSale)
                          Wrap(spacing: MizanSpacing.x2, children: [
                            TextButton(
                              key: Key('record-sale-${c.id}'),
                              onPressed: () => _recordSale(context, ref, owner, c, fmt),
                              child: Text(tr('سجّل البيع ده', 'Record this sale')),
                            ),
                            TextButton(
                              key: Key('declare-dup-${c.id}'),
                              onPressed: () => _declareDuplicate(context, ref, owner, c),
                              child: Text(tr('ده مكرر مش بيع تاني', 'This is a duplicate, not a second sale')),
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
                                child: Text(tr('شفتها بس، لسه مش محسوبة', 'I\'ve seen it, still not counted')),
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
                                child: Text(tr('رجّع نسختي', 'Restore my version')),
                              ),
                            TextButton(
                              key: Key('review-${c.id}'),
                              onPressed: () async {
                                final db = await ref.read(portfolioDbProvider.future);
                                if (!context.mounted) return;
                                if (!_guard(context, () => SyncEngine.markConflictReviewed(db.connection, owner, c.id))) return;
                                _refresh(ref);
                              },
                              child: Text(tr('تمام، راجعتها', 'OK, I\'ve reviewed it')),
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
