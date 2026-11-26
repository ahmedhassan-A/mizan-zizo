import 'package:decimal/decimal.dart';
import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/gold_ohlc.dart';
import '../../data/settings.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

/// شموع يومية عالمية للذهب (دولار/أونصة، يوم UTC). تظهر فقط لو فيه بيانات فعلية؛ بلا بيانات لا شيء يُرسم.
class GoldOhlcCard extends ConsumerWidget {
  const GoldOhlcCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = ref.watch(goldOhlcProvider).value ?? const <GoldOhlcDay>[];
    if (days.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    final format = ref.watch(formatProvider);
    final last = days.last;
    String usd(Decimal v) => '\$${format.number(v, decimals: 2)}';
    Widget cell(String k, Decimal v) => Expanded(
          child: Column(children: [
            Text(k, style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(usd(v), textDirection: TextDirection.ltr, style: TextStyle(color: p.text, fontSize: MizanType.s14)),
            ),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.only(top: MizanSpacing.x4),
      child: MizanCard(
        key: const Key('gold-ohlc-card'),
        margin: const EdgeInsets.all(4),
        child: Padding(
          padding: const EdgeInsets.all(MizanSpacing.x4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('شموع الذهب العالمي', 'Global gold candles'), style: TextStyle(color: p.text, fontSize: MizanType.s16)),
            Text(tr('دولار لكل أونصة، يوم كامل بتوقيت UTC. مش سعر المحلات في مصر.', 'USD per ounce, full UTC day. Not Egyptian shop prices.'),
                style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
            const SizedBox(height: MizanSpacing.x3),
            SizedBox(
              height: 96,
              width: double.infinity,
              child: CustomPaint(painter: CandlePainter(days, up: p.up, down: p.down, grid: p.hairline)),
            ),
            const SizedBox(height: MizanSpacing.x3),
            Row(children: [cell(tr('فتح', 'Open'), last.open), cell(tr('أعلى', 'High'), last.high)]),
            const SizedBox(height: MizanSpacing.x2),
            Row(children: [cell(tr('أقل', 'Low'), last.low), cell(tr('إغلاق', 'Close'), last.close)]),
            const SizedBox(height: MizanSpacing.x2),
            Text('${tr('آخر يوم مسجل', 'Last recorded day')}: ${last.day.year}-${last.day.month.toString().padLeft(2, '0')}-${last.day.day.toString().padLeft(2, '0')} · ${days.length == 1 ? tr('يوم واحد مسجل فقط', 'only one day recorded') : tr('${days.length} يوم مسجل', '${days.length} days recorded')}',
                style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          ]),
        ),
      ),
    );
  }
}

class CandlePainter extends CustomPainter {
  CandlePainter(this.days, {required this.up, required this.down, required this.grid});
  final List<GoldOhlcDay> days;
  final Color up;
  final Color down;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty) return;
    double d(Decimal v) => v.toDouble();
    final hi = days.map((x) => d(x.high)).reduce((a, b) => a > b ? a : b);
    final lo = days.map((x) => d(x.low)).reduce((a, b) => a < b ? a : b);
    final span = (hi - lo) == 0 ? 1.0 : hi - lo;
    double y(double v) => size.height - ((v - lo) / span) * size.height;
    final slot = size.width / days.length;
    final bodyW = (slot * 0.6).clamp(2.0, 14.0);
    canvas.drawLine(Offset(0, size.height), Offset(size.width, size.height), Paint()..color = grid);
    for (var i = 0; i < days.length; i++) {
      final c = days[i];
      final x = size.width - slot * (days.length - i) + slot / 2;
      final paint = Paint()..color = c.isUp ? up : down;
      canvas.drawLine(Offset(x, y(d(c.high))), Offset(x, y(d(c.low))), paint..strokeWidth = 1.5);
      final top = y(d(c.isUp ? c.close : c.open));
      final bot = y(d(c.isUp ? c.open : c.close));
      canvas.drawRect(Rect.fromLTRB(x - bodyW / 2, top, x + bodyW / 2, bot < top + 1 ? top + 1 : bot), paint);
    }
  }

  @override
  bool shouldRepaint(CandlePainter o) => o.days != days;
}
