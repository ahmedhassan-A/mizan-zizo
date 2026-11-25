import '../widgets/mizan_widgets.dart';
import 'package:decimal/decimal.dart';
import '../../core/format/numfmt.dart';
import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/portfolio_providers.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// بطاقة الملخص الأسبوعي (19.6): قيمة الأسبوع وتغيره وجملة واحدة بلا نصائح.
/// تظهر فقط عند وجود لقطة حقيقية أقدم من 7 أيام — لا تاريخ مُصطنع.
/// تُخفى بالسحب ولا تتكرر في نفس الأسبوع (SharedPreferences).
class WeeklySummaryCard extends ConsumerStatefulWidget {
  const WeeklySummaryCard({super.key, required this.currentTotal, this.forceShow = false});

  final Decimal currentTotal;

  /// وصول من إشعار الملخص (‎/wallet?from=weekly): يتجاوز إخفاء الأسبوع لهذي الزيارة فقط،
  /// بلا مسح سجل الإخفاء ولا تجاوز مفتاح الإعداد نفسه.
  final bool forceShow;

  @override
  ConsumerState<WeeklySummaryCard> createState() => _WeeklySummaryCardState();
}

class _WeeklySummaryCardState extends ConsumerState<WeeklySummaryCard> {
  static const _dismissedKey = 'weekly_summary_dismissed_week';
  bool _dismissedThisWeek = false;

  /// مفتاح أسبوع ISO تقريبي (سنة-رقم أسبوع) لتثبيت «لا تتكرر حتى الأسبوع التالي».
  static String _weekKey(DateTime d) {
    final thursday = d.toUtc().add(Duration(days: 3 - ((d.toUtc().weekday + 6) % 7)));
    final firstThursday = DateTime.utc(thursday.year);
    final week = 1 + (thursday.difference(firstThursday).inDays ~/ 7);
    return '${thursday.year}-W$week';
  }

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      final dismissed = prefs.getString(_dismissedKey);
      if (mounted) setState(() => _dismissedThisWeek = dismissed == _weekKey(DateTime.now()));
    });
  }

  Future<void> _dismiss() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dismissedKey, _weekKey(DateTime.now()));
    if (mounted) setState(() => _dismissedThisWeek = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(settingsProvider).weeklySummary) return const SizedBox.shrink();
    if (_dismissedThisWeek && !widget.forceShow) return const SizedBox.shrink();
    final dbAsync = ref.watch(portfolioDbProvider);
    final db = dbAsync.value;
    if (db == null) return const SizedBox.shrink();
    // نفس ختم المصدر فقط: لا يُخلط تاريخ تجريبي بمقارنة حقيقية أبدًا.
    final board = ref.watch(freshBoardProvider).value;
    final stamp = board?.stamp.name ?? 'demo';
    final g21 = board?['GOLD_21'];
    final pricesStale = g21 != null && g21.stale != StaleLevel.fresh;
    final old = db.oldestSnapshot(stamp: stamp);
    if (old == null) return const SizedBox.shrink();

    final p = context.palette;
    final format = ref.watch(formatProvider);
    final delta = widget.currentTotal - old.totalEgp;
    final pct = old.totalEgp == Decimal.zero || pricesStale
        ? null
        : (delta / old.totalEgp).toDecimal(scaleOnInfinitePrecision: 28) * Decimal.fromInt(100);
    // اتجاه العرض عند دقّة الحقل (عرض فقط): ما يُقرب إلى صفر يُعرض محايدًا.
    final deltaDs = MizanFormat.displaySign(delta, decimals: 0);
    final pctDs = pct == null ? 0 : MizanFormat.displaySign(pct, decimals: 1);

    return Dismissible(
      key: const ValueKey('weekly-summary'),
      direction: DismissDirection.horizontal,
      onDismissed: (_) => _dismiss(),
      child: MizanCard(
        child: Padding(
          padding: const EdgeInsets.all(MizanSpacing.x4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.calendar_view_week_outlined, size: 20, color: p.gold),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(tr('ملخص أسبوعك', 'Your week summary'),
                        style: TextStyle(
                            color: p.text, fontSize: MizanType.s14, fontWeight: FontWeight.w600)),
                  ),
                  if (pct != null)
                    Icon(
                      deltaDs > 0 ? Icons.arrow_upward : deltaDs < 0 ? Icons.arrow_downward : Icons.remove,
                      size: 18,
                      color: deltaDs > 0 ? p.up : deltaDs < 0 ? p.down : p.faint,
                    ),
                  IconButton(
                    tooltip: tr('اخفِ ملخص الأسبوع', 'Hide the weekly summary'),
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: Icon(Icons.close, size: 18, color: p.faint),
                    onPressed: _dismiss,
                  ),
                ],
              ),
              Text(
                      pricesStale
                          ? tr('الأسعار متأخرة دلوقتي، فمفيش نسبة تغير للأسبوع. قيمة محفظتك التقديرية بآخر سعر متاح ${format.egp(widget.currentTotal)}', 'Prices are delayed now, so there is no weekly change. Your estimated portfolio value at the latest available price is ${format.egp(widget.currentTotal)}')
                          : pct == null
                          ? tr('قيمة محفظتك التقديرية النهارده ${format.egp(widget.currentTotal)}', 'Your estimated portfolio value today is ${format.egp(widget.currentTotal)}')
                          : tr(
                              'قيمة محفظتك التقديرية النهارده ${format.egp(widget.currentTotal)} — فرق عن لقطة قديمة '  // l10n-ok: inside a multi-line tr-call; English twin follows
                              '${ltrIsolate('${deltaDs > 0 ? '+' : deltaDs < 0 ? '−' : ''}${format.egp(delta.abs())}')}'
                              ' ${ltrIsolate('(${pctDs > 0 ? '+' : pctDs < 0 ? '−' : ''}${format.number(pct.abs(), decimals: 1)}%)')}'
                              ' — مش عائد: الإضافة والبيع بيأثروا',  // l10n-ok: inside a multi-line tr-call; English twin follows
                              'Your estimated portfolio value today is ${format.egp(widget.currentTotal)} - change from an old snapshot '
                              '${ltrIsolate('${deltaDs > 0 ? '+' : deltaDs < 0 ? '−' : ''}${format.egp(delta.abs())}')}'
                              ' ${ltrIsolate('(${pctDs > 0 ? '+' : pctDs < 0 ? '−' : ''}${format.number(pct.abs(), decimals: 1)}%)')}'
                              ' - not a return: additions and sales affect it',
                            ),
                      style: TextStyle(color: p.muted, fontSize: MizanType.s12, height: 1.5),
                    ),
                    if (g21?.rawEgpPerGram != null)
                      Text(tr('عيار 21: ${format.egp(g21!.rawEgpPerGram!)} للجرام', 'Karat 21: ${format.egp(g21!.rawEgpPerGram!)} per gram'),
                          style: TextStyle(color: p.muted, fontSize: MizanType.s12, height: 1.5)),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: () => ref.read(settingsProvider.notifier).setWeeklySummary(false),
                  child: Text(tr('وقّف الملخص الأسبوعي', 'Stop the weekly summary'), style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
