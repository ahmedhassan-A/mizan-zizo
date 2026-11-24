import 'package:mizan/src/core/clock.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../core/money/money.dart';
import '../../data/alerts_db.dart';
import '../../data/alerts_providers.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../engines/alert_engine.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../wallet/wallet_goals_sales.dart' show SaveErrorNote;
import '../widgets/mizan_widgets.dart';

/// التنبيهات بعد الدخول (7.5): نشطة/اتفعلت، إنشاء بمراعاة الأساس، 409 ودية، تجميد عند قِدم الأسعار.
class AlertsHome extends ConsumerStatefulWidget {
  const AlertsHome({super.key, this.initialFired = false});

  /// الرابط العميق /alerts?tab=fired يفتح تبويب «اتفعلت» (3.7).
  final bool initialFired;

  @override
  ConsumerState<AlertsHome> createState() => _AlertsHomeState();
}

class _AlertsHomeState extends ConsumerState<AlertsHome> {
  late int _tab = widget.initialFired ? 1 : 0;

  @override
  void didUpdateWidget(AlertsHome old) {
    super.didUpdateWidget(old);
    // فرع التنبيهات يبقى حيًّا في الموجّه: رابط عميق جديد ?tab=fired يجب أن يفتح «اتفعلت» حتى لو سبقت زيارة.
    if (widget.initialFired && !old.initialFired) _tab = 1;
  }

  @override
  Widget build(BuildContext context) {
    final rules = ref.watch(alertRulesProvider);
    final events = ref.watch(alertEventsProvider);
    final p = context.palette;

    return Column(
      children: [
        // بطاقة الإشعارات: صادقة بلا محاكاة — الإشعارات الفعلية تنتظر نشر التطبيق.
        Card(
          margin: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 0),
          child: Padding(
            padding: const EdgeInsets.all(MizanSpacing.x4),
            child: Row(
              children: [
                Icon(Icons.notifications_outlined, color: p.faint),
                const SizedBox(width: MizanSpacing.x2),
                Expanded(
                  child: Text(
                    'إشعارات الجهاز لسه مش موصولة — خدمة التوصيل لم تُجهز بعد. التنبيهات بتتحفظ وتتقيم جوه التطبيق دلوقتي',
                    style: TextStyle(color: p.muted, fontSize: MizanType.s12),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(MizanSpacing.x4),
          child: Builder(builder: (context) {
            // خط كبير: نكدّس الصفوف بدل ضغط التبويبين حتى لا يُقصّ النص.
            final large = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
            final tabs = SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 0, label: Text('نشطة')),
                ButtonSegment(value: 1, label: Text('اتفعلت')),
              ],
              selected: {_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            );
            final add = FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: p.onGold),
              onPressed: () => showAddAlertSheet(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('تنبيه جديد'),
            );
            if (large) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [tabs, const SizedBox(height: MizanSpacing.x2), add],
              );
            }
            return Row(children: [Expanded(child: tabs), const SizedBox(width: MizanSpacing.x2), add]);
          }),
        ),
        Expanded(
          child: _tab == 0 ? _ActiveTab(rules: rules) : _FiredTab(events: events),
        ),
      ],
    );
  }
}

String _basisLabel(AlertBasis b) => switch (b) {
      AlertBasis.raw => 'خام',
      AlertBasis.buy => 'لو هتشتري',
      AlertBasis.sell => 'لو هتبيع كسر',
    };

String _sinceText(DateTime? ts, MizanFormat format) {
  if (ts == null) return 'لم يتفعل';
  return ageLabel(ts, mizanNow());
}

class _ActiveTab extends ConsumerWidget {
  const _ActiveTab({required this.rules});

  final AsyncValue<List<AlertRule>> rules;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    return switch (rules) {
      AsyncData(:final value) when value.isEmpty => Center(
          child: Text('مفيش تنبيهات لسه — اعمل أول تنبيه', style: TextStyle(color: p.muted))),
      AsyncData(:final value) => ListView.builder(
          padding: EdgeInsets.fromLTRB(MizanSpacing.x4, 0, MizanSpacing.x4, 120 + MediaQuery.paddingOf(context).bottom),
          itemCount: value.length,
          itemBuilder: (ctx, i) => _RuleRow(rule: value[i], format: format),
        ),
      AsyncError() => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Text('مقدرناش نحمّل التنبيهات دلوقتي.',
                  textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
            ),
            TextButton(onPressed: () => ref.invalidate(alertRulesProvider), child: const Text('حاول تاني')),
          ])),
      _ => const SkeletonBlocks(heights: [80, 80, 80]),
    };
  }
}

class _RuleRow extends ConsumerWidget {
  const _RuleRow({required this.rule, required this.format});

  final AlertRule rule;
  final MizanFormat format;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final asset = kAssetByCode[rule.assetCode];
    final title = rule.kind == AlertKind.threshold
        ? '${asset?.nameAr ?? rule.assetCode} — لما ${rule.direction == AlertDirection.above ? 'يوصل فوق' : 'ينزل تحت'} '
            '${format.egp(rule.thresholdEgp!)} (${_basisLabel(rule.basis)})'
        : '${asset?.nameAr ?? rule.assetCode} — لما يتحرك ${format.number(rule.changePct!, decimals: 1)}% (${_basisLabel(rule.basis)})';
    final created = rule.createdAt;
    return Card(
      margin: const EdgeInsets.only(bottom: MizanSpacing.x2),
      child: InkWell(
        onTap: () => _editLimit(context, ref),
        onLongPress: () => _editLimit(context, ref),
        child: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x3),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: TextStyle(color: p.text, fontSize: MizanType.s14)),
                  if (rule.kind == AlertKind.changePct)
                    Text('مش بيتفعل لسه: مفيش إغلاق أمس متحقق منه',
                        style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                  Text(
                    '${created == null ? '' : 'اتعمل ${ageLabel(created, mizanNow())} · '}آخر تفعيل: ${_sinceText(rule.lastTriggeredAt, format)}',
                    style: TextStyle(color: p.faint, fontSize: MizanType.s12),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: Switch(
                value: rule.active,
                onChanged: (v) async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await ref.read(alertRulesProvider.notifier).setActive(rule.id, v);
                  if (!ok) {
                    messenger.showSnackBar(const SnackBar(content: Text('مقدرناش نحفظ التغيير، حاول تاني')));
                  }
                },
              ),
            ),
            IconButton(
              icon: Icon(Icons.delete_outline, color: p.faint),
              onPressed: () async {
                final notifier = ref.read(alertRulesProvider.notifier);
                final messenger = ScaffoldMessenger.of(context);
                AlertRule? removed;
                try {
                  removed = await notifier.remove(rule.id);
                } catch (_) {
                  messenger.showSnackBar(const SnackBar(content: Text('مقدرناش نمسح التنبيه، وهو لسه موجود. حاول تاني.')));
                  return;
                }
                if (removed == null || !context.mounted) return;
                final gone = removed;
                messenger.showSnackBar(SnackBar(
                  duration: const Duration(seconds: 6),
                  content: const Text('اتمسح'),
                  action: SnackBarAction(
                      label: 'تراجع',
                      onPressed: () async {
                        try {
                          await notifier.restore(gone);
                        } catch (_) {
                          messenger.showSnackBar(const SnackBar(content: Text('مقدرناش نرجّع التنبيه. حاول تاني.')));
                        }
                      }),
                ));
              },
            ),
          ],
        ),
        ),
      ),
    );
  }

  /// تعديل الحد (7.5): الأصل والاتجاه والأساس كما هي؛ مطابقة تنبيه نشط آخر تُرفض بودّ.
  Future<void> _editLimit(BuildContext context, WidgetRef ref) async {
    final isPct = rule.kind == AlertKind.changePct;
    final current = isPct ? rule.changePct : rule.thresholdEgp;
    final ctrl = TextEditingController(text: current?.toString() ?? '');
    final key = GlobalKey<FormState>();
    Decimal? parse(String v) => isPct
        ? parseGreaterThanZero(v, max: Decimal.fromInt(50), maxScale: 2)
        : parseGreaterThanZero(v, maxScale: 2);
    final messenger = ScaffoldMessenger.of(context);
    var dupFound = false;
    String? failure;
    var busy = false;
    final errKey = GlobalKey();
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          scrollable: true,
          title: Text(isPct ? 'تعديل نسبة الحركة' : 'تعديل الحد'),
          content: Form(
            key: key,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: ctrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: isPct ? 'نسبة الحركة % (حتى 50)' : 'الحد بالجنيه'),
                validator: (v) => parse(v ?? '') == null ? (isPct ? 'النسبة مش مظبوطة' : 'الحد مش مظبوط') : null,
              ),
              if (failure != null)
                Padding(
                  key: errKey,
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(failure!, key: const Key('save-error'), textAlign: TextAlign.start, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.of(ctx).pop(), child: const Text('إلغاء')),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (!key.currentState!.validate()) return;
                      final value = parse(ctrl.text)!;
                      if (value == current) {
                        Navigator.of(ctx).pop();
                        return;
                      }
                      setS(() {
                        busy = true;
                        failure = null;
                      });
                      try {
                        final dup = await ref.read(alertRulesProvider.notifier).updateLimit(rule.id, value);
                        dupFound = dup != null;
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      } catch (_) {
                        if (!ctx.mounted) return;
                        setS(() {
                          busy = false;
                          failure = 'مقدرناش نحفظ الحد الجديد. راجع الحد الحالي وحاول تاني.';
                        });
                        // مع الخط الكبير ولوحة المفاتيح قد تقع الرسالة خارج الجزء الظاهر: نمرّر إليها.
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          final c = errKey.currentContext;
                          if (c != null) Scrollable.ensureVisible(c, duration: Duration.zero);
                        });
                      }
                    },
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (dupFound) {
      messenger.showSnackBar(const SnackBar(content: Text('عندك تنبيه زيه شغال بالفعل')));
    }
  }
}

class _FiredTab extends ConsumerWidget {
  const _FiredTab({required this.events});

  final AsyncValue<List<AlertEvent>> events;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    final rules = ref.watch(alertRulesProvider).value ?? const <AlertRule>[];
    final isDemo = ref.watch(freshBoardProvider).value?.stamp == SourceStamp.demo;
    return switch (events) {
      AsyncData(:final value) when value.isEmpty =>
        Center(child: Text('لسه مفيش تنبيه اتفعل', style: TextStyle(color: p.muted))),
      AsyncData(:final value) => ListView.builder(
          padding: EdgeInsets.fromLTRB(MizanSpacing.x4, 0, MizanSpacing.x4, 120 + MediaQuery.paddingOf(context).bottom),
          itemCount: value.length + 1 + (isDemo ? 1 : 0),
          itemBuilder: (ctx, i) {
            if (i == 0) {
              final hasUnread = value.any((e) => !e.read);
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: hasUnread
                      ? () async {
                          final db = await ref.read(alertsDbProvider.future);
                          db.markAllRead();
                          ref.invalidate(alertEventsProvider);
                        }
                      : null,
                  child: const Text('تعليم الكل كمقروء'),
                ),
              );
            }
            i -= 1;
            if (isDemo && i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: MizanSpacing.x2),
                child: Text('الأحداث دي متقيّمة على أسعار تجريبية دلوقتي',
                    style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
              );
            }
            final e = value[isDemo ? i - 1 : i];
            final rule = rules.where((r) => r.id == e.alertId).firstOrNull;
            final asset = rule == null ? null : kAssetByCode[rule.assetCode];
            return Card(
              margin: const EdgeInsets.only(bottom: MizanSpacing.x2),
              child: ListTile(
                leading: e.read ? null : ExcludeSemantics(child: Icon(Icons.circle, size: 10, color: p.gold)),
                title: Text(
                  rule == null
                      ? 'تنبيه محذوف'
                      : 'وصل ${asset?.nameAr ?? rule.assetCode} لـ ${format.egp(e.priceEgp)} (${_basisLabel(rule.basis)})',
                  style: TextStyle(color: p.text, fontSize: MizanType.s14),
                ),
                subtitle: Text(
                  '${e.read ? '' : 'جديد · '}${ageLabel(e.firedAt, mizanNow())}',
                  style: TextStyle(color: p.faint, fontSize: MizanType.s12),
                ),
              ),
            );
          },
        ),
      AsyncError() => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Text('مقدرناش نحمّل سجل التنبيهات دلوقتي.',
                  textAlign: TextAlign.center, style: TextStyle(color: context.palette.muted)),
            ),
            TextButton(onPressed: () => ref.invalidate(alertEventsProvider), child: const Text('حاول تاني')),
          ])),
      _ => const SkeletonBlocks(heights: [72, 72, 72]),
    };
  }
}

/// نموذج «تنبيه جديد» (7.5 تشريح): نوع/أصل/اتجاه/حد/أساس/تهدئة.
Future<void> showAddAlertSheet(BuildContext context, {String? presetAsset}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _AddAlertSheet(presetAsset: presetAsset),
    ),
  );
}

class _AddAlertSheet extends ConsumerStatefulWidget {
  const _AddAlertSheet({this.presetAsset});

  final String? presetAsset;

  @override
  ConsumerState<_AddAlertSheet> createState() => _AddAlertSheetState();
}

class _AddAlertSheetState extends ConsumerState<_AddAlertSheet> {
  final _formKey = GlobalKey<FormState>();
  final _threshold = TextEditingController();
  final _pct = TextEditingController();
  late String _asset = widget.presetAsset ?? 'GOLD_21';
  AlertKind _kind = AlertKind.threshold;
  AlertDirection _direction = AlertDirection.above;
  AlertBasis _basis = AlertBasis.raw;
  int _cooldown = 60;
  bool _advanced = false;
  bool _saving = false;
  bool _failed = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final board = ref.watch(freshBoardProvider).value;
    final quote = board?[_asset];
    final current = _basis == AlertBasis.buy
        ? quote?.buyEgp
        : _basis == AlertBasis.sell
            ? quote?.sellEgp
            : (quote?.rawEgpPerGram ?? quote?.rawEgp);
    final format = ref.watch(formatProvider);
    final tradeable = board?.isTradeable(_asset) ?? false;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تنبيه جديد', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: MizanSpacing.x3),
              SegmentedButton<AlertKind>(
                segments: const [
                  ButtonSegment(value: AlertKind.threshold, label: Text('عند سعر')),
                  ButtonSegment(value: AlertKind.changePct, label: Text('عند حركة')),
                ],
                selected: {_kind},
                onSelectionChanged: (s) => setState(() => _kind = s.first),
              ),
              const SizedBox(height: MizanSpacing.x2),
              DropdownButtonFormField<String>(
                initialValue: _asset,
                decoration: const InputDecoration(labelText: 'الأصل'),
                items: [
                  for (final a in kAssets.where((a) => a.isMetal))
                    DropdownMenuItem(value: a.code, child: Text(a.nameAr)),
                ],
                onChanged: (v) => setState(() => _asset = v ?? _asset),
              ),
              const SizedBox(height: MizanSpacing.x2),
              if (_kind == AlertKind.threshold) ...[
                Row(
                  children: [
                    Expanded(
                      child: _DirectionButton(
                        label: 'لما يوصل فوق',
                        icon: Icons.arrow_upward,
                        selected: _direction == AlertDirection.above,
                        onTap: () => setState(() => _direction = AlertDirection.above),
                      ),
                    ),
                    const SizedBox(width: MizanSpacing.x2),
                    Expanded(
                      child: _DirectionButton(
                        label: 'لما ينزل تحت',
                        icon: Icons.arrow_downward,
                        selected: _direction == AlertDirection.below,
                        onTap: () => setState(() => _direction = AlertDirection.below),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: MizanSpacing.x2),
                TextFormField(
                  controller: _threshold,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'الحد بالجنيه',
                    helperText: current == null
                        ? null
                        : 'السعر دلوقتي: ${format.egp(current)}${board?.stamp == SourceStamp.demo ? ' (تجريبي)' : ''}',
                  ),
                  validator: (v) =>
                      parseGreaterThanZero(v ?? '', maxScale: 2) == null ? 'الحد مش مظبوط' : null,
                ),
              ] else ...[
                TextFormField(
                  controller: _pct,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'نسبة الحركة % (حتى 50)',
                    helperMaxLines: 4,
                    helperText: 'تنبيه الحركة بيقارن بإغلاق أمس بتوقيت القاهرة. النسخة دي لسه مفيهاش إغلاق أمس متحقق منه، فالتنبيه ده هيتحفظ لكن مش هيتفعل غير لما الإغلاق يتوفر.',
                  ),
                  validator: (v) =>
                      parseGreaterThanZero(v ?? '', max: Decimal.fromInt(50), maxScale: 2) == null
                          ? 'النسبة مش مظبوطة'
                          : null,
                ),
              ],
              const SizedBox(height: MizanSpacing.x2),
              DropdownButtonFormField<AlertBasis>(
                initialValue: _basis,
                decoration: const InputDecoration(
                  labelText: 'الأساس',
                  helperText: 'خام = سعر الجرام الصافي؛ الباقي بعد قواعد البيع والشراء',
                ),
                items: const [
                  DropdownMenuItem(value: AlertBasis.raw, child: Text('خام')),
                  DropdownMenuItem(value: AlertBasis.buy, child: Text('لو هتشتري')),
                  DropdownMenuItem(value: AlertBasis.sell, child: Text('لو هتبيع كسر')),
                ],
                onChanged: (v) => setState(() => _basis = v ?? AlertBasis.raw),
              ),
              TextButton(
                onPressed: () => setState(() => _advanced = !_advanced),
                child: Text(_advanced ? 'اخفِ المتقدم' : 'خيارات متقدمة'),
              ),
              if (_advanced)
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 15, label: Text('15د')),
                    ButtonSegment(value: 30, label: Text('30د')),
                    ButtonSegment(value: 60, label: Text('60د')),
                    ButtonSegment(value: 1440, label: Text('يوم')),
                  ],
                  selected: {_cooldown},
                  onSelectionChanged: (s) => setState(() => _cooldown = s.first),
                ),
              const SizedBox(height: MizanSpacing.x3),
              SaveErrorNote(_failed),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: p.gold,
                  foregroundColor: p.onGold,
                  minimumSize: const Size(0, 44),
                ),
                onPressed: _saving ? null : () => _save(tradeable),
                child: Text(_saving ? 'بيتم الحفظ...' : 'احفظ التنبيه'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save(bool tradeable) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    // التنبيه على سعر قديم فخ (7.5 أخطاء الشاشة).
    if (!tradeable) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('الأسعار واقفة دلوقتي، جرب بعد شوية')));
      return;
    }
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final rule = AlertRule(
        id: 'alert-${DateTime.now().microsecondsSinceEpoch}',
        assetCode: _asset,
        kind: _kind,
        direction: _kind == AlertKind.threshold ? _direction : null,
        thresholdEgp: _kind == AlertKind.threshold ? parseGreaterThanZero(_threshold.text, maxScale: 2) : null,
        changePct: _kind == AlertKind.changePct ? parseGreaterThanZero(_pct.text, max: Decimal.fromInt(50), maxScale: 2) : null,
        basis: _basis,
        cooldownMin: _cooldown,
      );
      final dup = await ref.read(alertRulesProvider.notifier).createOrDuplicate(rule);
      if (!mounted) return;
      if (dup != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('عندك تنبيه زيه شغال بالفعل')));
        setState(() => _saving = false);
        return;
      }
      Navigator.of(context).pop();
    } on AlertLimitReached {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('وصلت للحد الأقصى ٢٠٠ تنبيه. امسح تنبيهات قديمة قبل ما تضيف جديد')));
      }
    } catch (_) {
      // لا نجاح معروض ولا إغلاق: المدخلات باقية والزر يعود (الكتابة المحلية فشلت).
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class _DirectionButton extends StatelessWidget {
  const _DirectionButton({required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(MizanRadii.md),
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: selected ? p.gold.withValues(alpha: 0.15) : p.surface,
          borderRadius: BorderRadius.circular(MizanRadii.md),
          border: Border.all(color: selected ? p.gold : p.hairline),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: selected ? p.gold : p.muted),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(color: selected ? p.gold : p.muted, fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
