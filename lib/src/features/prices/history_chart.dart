import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
import 'package:material_ui/material_ui.dart';

import 'package:decimal/decimal.dart';

import '../../core/clock.dart';
import '../../core/format/numfmt.dart';
import '../../data/price_history.dart';
import '../../data/settings.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

final priceSeriesProvider = FutureProvider.family<List<DatedPrice>, String>((ref, code) {
  return ref.watch(priceHistoryProvider).series(code);
});

enum HistoryRange { week, month, year, all }

extension on HistoryRange {
  String get label => switch (this) { HistoryRange.week => tr('أسبوع', 'Week'), HistoryRange.month => tr('شهر', 'Month'), HistoryRange.year => tr('سنة', 'Year'), HistoryRange.all => tr('الكل', 'All') };
  int? get days => switch (this) { HistoryRange.week => 7, HistoryRange.month => 30, HistoryRange.year => 365, HistoryRange.all => null };
}

/// نقاط المدى المختار من السلسلة المسجلة فقط (لا استيفاء). المدى يُحسب من اليوم المحلي الحالي.
List<DatedPrice> pointsInRange(List<DatedPrice> all, HistoryRange r, DateTime now) {
  final d = r.days;
  if (d == null) return all;
  final today = DateTime(now.year, now.month, now.day);
  final from = today.subtract(Duration(days: d - 1));
  return [for (final p in all) if (!p.date.isBefore(from)) p];
}

/// هل النقطتان في يومين متتاليين؟ الخط يُرسم بينهما فقط؛ أي فجوة تكسر الخط ولا تُوصَل.
bool areConsecutiveDays(DateTime a, DateTime b) {
  final x = DateTime.utc(a.year, a.month, a.day);
  final y = DateTime.utc(b.year, b.month, b.day);
  return y.difference(x).inDays == 1;
}

/// سجل السعر المسجل على الجهاز (7.2): نقاط يومية حقيقية فقط، فجوات ظاهرة، بلا شموع ولا OHLC.
class HistoryChart extends ConsumerStatefulWidget {
  const HistoryChart({super.key, required this.code, required this.supported});
  final String code;

  /// الأصول التي يسجّلها السجل المحلي فقط (سعر جرام عالمي). غيرها: نقول إنه غير متاح.
  final bool supported;

  @override
  ConsumerState<HistoryChart> createState() => _HistoryChartState();
}

class _HistoryChartState extends ConsumerState<HistoryChart> {
  HistoryRange _range = HistoryRange.month;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    if (!widget.supported) {
      return Text(tr('مفيش سجل أسعار محفوظ للأصل ده.', 'No saved price history for this asset.'), style: TextStyle(color: p.muted, fontSize: MizanType.s12));
    }
    final series = ref.watch(priceSeriesProvider(widget.code));
    return series.when(
      loading: () => const SkeletonBox(height: 120),
      error: (_, _) => Text(tr('مقدرناش نقرا سجل الأسعار المحفوظ.', 'Couldn\'t read the saved price history.'), style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
      data: (all) {
        final pts = pointsInRange(all, _range, mizanNow());
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: MizanSpacing.x2, children: [
            for (final r in HistoryRange.values)
              ChoiceChip(
                label: Text(r.label),
                selected: r == _range,
                onSelected: (_) => setState(() => _range = r),
                selectedColor: p.gold,
                labelStyle: TextStyle(color: r == _range ? p.onGold : p.text),
              ),
          ]),
          const SizedBox(height: MizanSpacing.x2),
          if (pts.length < 2)
            Text(
              all.isEmpty
                  ? tr('السجل بيبدأ من أول تشغيل على الجهاز ده، ولسه مفيش أيام متسجلة.', 'History starts from the first run on this device, and no days are recorded yet.')
                  : tr('مفيش نقطتين متسجلين في المدى ده. المتسجل على الجهاز ${all.length} يوم بس.', 'Fewer than two points in this range. The device has only ${all.length} recorded day(s).'),
              style: TextStyle(color: p.muted, fontSize: MizanType.s14),
            )
          else
            _ChartWithAxes(pts: pts, format: format),
          if (pts.length >= 2) ...[
            const SizedBox(height: MizanSpacing.x3),
            _PointsList(pts: pts, format: format),
          ],
          const SizedBox(height: MizanSpacing.x2),
          Text(tr('من لقطات يومية سجّلها الجهاز بنفسه، مش مصدر تاريخي. الأيام الناقصة بتفضل فاضية.', 'From daily snapshots this device recorded itself, not a historical source. Missing days stay empty.'),
              style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.5)),
        ]);
      },
    );
  }
}

class _SeriesPainter extends CustomPainter {
  _SeriesPainter(this.pts, this.line, this.grid, this.dim);
  final List<DatedPrice> pts;
  final Color line;
  final Color grid;
  final Color dim;

  @override
  void paint(Canvas canvas, Size size) {
    final vals = [for (final p in pts) p.priceEgpPerGram.toDouble()];
    var lo = vals.reduce((a, b) => a < b ? a : b);
    var hi = vals.reduce((a, b) => a > b ? a : b);
    if (hi == lo) {
      hi += 1;
      lo -= 1;
    }
    final t0 = DateTime.utc(pts.first.date.year, pts.first.date.month, pts.first.date.day);
    final span = DateTime.utc(pts.last.date.year, pts.last.date.month, pts.last.date.day).difference(t0).inDays;
    const pad = 8.0;
    Offset at(int i) {
      final d = DateTime.utc(pts[i].date.year, pts[i].date.month, pts[i].date.day).difference(t0).inDays;
      final x = pad + (size.width - 2 * pad) * (span == 0 ? 0 : d / span);
      final y = pad + (size.height - 2 * pad) * (1 - (vals[i] - lo) / (hi - lo));
      return Offset(x, y);
    }

    canvas.drawLine(Offset(0, size.height - 0.5), Offset(size.width, size.height - 0.5), Paint()..color = grid);
    final stroke = Paint()
      ..color = line
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 1; i < pts.length; i++) {
      if (areConsecutiveDays(pts[i - 1].date, pts[i].date)) canvas.drawLine(at(i - 1), at(i), stroke);
    }
    final dot = Paint()..color = line;
    for (var i = 0; i < pts.length; i++) {
      canvas.drawCircle(at(i), 3, dot);
    }
  }

  @override
  bool shouldRepaint(_SeriesPainter old) => old.pts != pts || old.line != line;
}


/// اتجاه لصيقة المحور يتبع لغة الواجهة: عربي RTL وإنجليزي LTR حتى لا ينعكس ترتيب الوحدة («/g EGP 3,000»).
Widget _dir(Widget w) => Directionality(textDirection: UiLang.english ? TextDirection.ltr : TextDirection.rtl, child: w);

/// الرسم مع محاور مكتوبة: أعلى/أدنى سعر (ج للجرام) على اليسار، وأول/آخر تاريخ مسجل أسفله.
class _ChartWithAxes extends StatelessWidget {
  const _ChartWithAxes({required this.pts, required this.format});
  final List<DatedPrice> pts;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final vals = [for (final x in pts) x.priceEgpPerGram];
    final hi = vals.reduce((a, b) => a > b ? a : b);
    final lo = vals.reduce((a, b) => a < b ? a : b);
    final small = TextStyle(color: p.muted, fontSize: MizanType.s12);
    return Semantics(
      label: tr(
          'رسم سعر الجرام من ${pts.length} يوم متسجل على الجهاز، من ${format.dateLabel(pts.first.date)} إلى ${format.dateLabel(pts.last.date)}. '  // l10n-ok: inside a multi-line tr-call; English twin follows
          'أقل سعر ${format.egpExact(lo)} للجرام وأعلى سعر ${format.egpExact(hi)} للجرام',  // l10n-ok: inside a multi-line tr-call; English twin follows
          'Price-per-gram chart over ${pts.length} days saved on this device, from ${format.dateLabel(pts.first.date)} to ${format.dateLabel(pts.last.date)}. '
          'Lowest ${format.egpExact(lo)} per gram, highest ${format.egpExact(hi)} per gram'),
      excludeSemantics: true,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(alignment: Alignment.centerLeft, child: _dir(Text('${ltrIsolate(format.egpExact(hi))} ${tr('للجرام', '/g')}', style: small))),
          const SizedBox(height: 4),
          SizedBox(
            height: 140,
            child: CustomPaint(painter: _SeriesPainter(pts, p.gold, p.hairline, p.muted)),
          ),
          const SizedBox(height: 4),
          Align(alignment: Alignment.centerLeft, child: _dir(Text('${ltrIsolate(format.egpExact(lo))} ${tr('للجرام', '/g')}', style: small))),
          const SizedBox(height: 2),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(format.dateLabel(pts.first.date), style: small),
            Text(format.dateLabel(pts.last.date), style: small),
          ]),
        ]),
      ),
    );
  }
}

/// القائمة المرافقة: كل نقطة مسجلة بتاريخها وسعرها (الأحدث أولًا، آخر 14 نقطة). لا استيفاء.
class _PointsList extends StatelessWidget {
  const _PointsList({required this.pts, required this.format});
  final List<DatedPrice> pts;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final shown = pts.reversed.take(14).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(tr('الأيام المتسجلة (سعر الجرام)', 'Recorded days (price per gram)'), style: TextStyle(color: p.text, fontSize: MizanType.s14, fontWeight: FontWeight.w600))),
      for (var i = 0; i < shown.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Flexible(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(format.dateLabel(shown[i].date), style: TextStyle(color: p.muted, fontSize: MizanType.s14)))),
            const SizedBox(width: MizanSpacing.x3),
            Flexible(
                child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text('${ltrIsolate(format.egpExact(shown[i].priceEgpPerGram))} ${tr('للجرام', '/g')}',
                        style: TextStyle(color: p.text, fontSize: MizanType.s14)))),
          ]),
        ),
      if (pts.length > shown.length)
        Text(tr('والأقدم (${format.number(Decimal.fromInt(pts.length - shown.length))} يوم) مش معروض هنا.', 'Older (${format.number(Decimal.fromInt(pts.length - shown.length))} days) not shown here.'),
            style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
    ]);
  }
}
