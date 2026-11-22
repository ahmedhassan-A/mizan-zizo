import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/numfmt.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// شارة التغير: سهم دائمًا مع اللون (5.3: لا لون وحده يحمل معنى).
/// ممنوع طباعة «0.00%» إلا إذا حُسبت فعلًا صفرًا من إغلاق حقيقي (9.8).
class ChangeBadge extends StatelessWidget {
  const ChangeBadge({super.key, required this.changePct, required this.format});

  final Decimal? changePct;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (changePct == null) {
      return Text('—', style: TextStyle(color: p.faint, fontSize: MizanType.s14));
    }
    final v = changePct!;
    final Color color;
    final IconData arrow;
    if (v > Decimal.zero) {
      color = p.up;
      arrow = Icons.arrow_drop_up;
    } else if (v < Decimal.zero) {
      color = p.down;
      arrow = Icons.arrow_drop_down;
    } else {
      color = p.faint; // باهت للصفر الحقيقي
      arrow = Icons.remove;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      children: [
        Icon(arrow, color: color, size: 20),
        Text(
          format.percent(v, alwaysSign: true),
          style: TextStyle(
            color: color,
            fontSize: MizanType.s14,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// ختم المصدر (9.10) مع شارة القِدم عند اللزوم.
class StampBadge extends StatelessWidget {
  const StampBadge({super.key, required this.stamp, this.stale, this.capturedAt, this.fxAsOf, this.onTap, this.now});

  final SourceStamp stamp;
  final StaleLevel? stale;
  final DateTime? capturedAt;

  /// مرجع حساب القِدم؛ الافتراضي الساعة الحالية (يُحقن في الاختبارات حتى لا يتغير الناتج مع الزمن).
  final DateTime? now;

  /// تاريخ سعر الصرف المرجعي (يومي): يُعرض منفصلًا حتى لا يوحي وقت المعدن بحداثة الصرف.
  final DateTime? fxAsOf;
  final VoidCallback? onTap;

  String get _label => switch (stamp) {
        SourceStamp.global => 'السوق العالمي',
        SourceStamp.local => 'سوق محلي',
        SourceStamp.demo => 'بيانات تجريبية',
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final showStale = stale != null && stale != StaleLevel.fresh;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(MizanRadii.pill),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(
            stamp == SourceStamp.demo ? Icons.science_outlined : Icons.public,
            size: 14,
            color: p.faint,
          ),
          const SizedBox(width: 4),
          Text(_label, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          if (showStale) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: p.warn.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(MizanRadii.pill),
              ),
              child: Text(
                stale == StaleLevel.outdated ? 'غير محدّث' : 'متأخر',
                style: TextStyle(color: p.warn, fontSize: MizanType.s12),
              ),
            ),
          ],
          if (capturedAt != null) ...[
            const SizedBox(width: 6),
            Text(
              stalenessText((now ?? DateTime.now()).difference(capturedAt!)),
              style: TextStyle(color: p.faint, fontSize: MizanType.s12),
            ),
          ],
          if (fxAsOf != null && stamp == SourceStamp.global) ...[
            const SizedBox(width: 6),
            Text(
              '· سعر الصرف مرجعي يومي بتاريخ ${fxAsOf!.year}/${fxAsOf!.month.toString().padLeft(2, '0')}/${fxAsOf!.day.toString().padLeft(2, '0')}',
              style: TextStyle(color: p.faint, fontSize: MizanType.s12),
            ),
          ],
        ],
      ),
    );
  }
}

/// رسم خطي ذهبي بسيط (sparkline) بنقطة أخيرة — بلا زخرف (مرجع C).
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.points, this.height = 48, this.glow = false});

  final List<double> points;
  final double height;

  /// التوهج مقنن: فقط لخط الرسم البياني البطل (5.2 قاعدة 5).
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SparklinePainter(points, p.gold, glow)),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.points, this.color, this.glow);

  final List<double> points;
  final Color color;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final min = points.reduce((a, b) => a < b ? a : b);
    final max = points.reduce((a, b) => a > b ? a : b);
    final range = (max - min) == 0 ? 1.0 : (max - min);
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * i / (points.length - 1);
      final y = size.height - ((points[i] - min) / range) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    if (glow) {
      canvas.drawPath(
          path,
          Paint()
            ..color = color.withValues(alpha: 0.25)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 6
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    }
    canvas.drawPath(path, paint);
    // النقطة الأخيرة.
    final lastX = size.width;
    final lastY = size.height - ((points.last - min) / range) * size.height;
    canvas.drawCircle(Offset(lastX, lastY), 3.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.points != points || old.color != color;
}

/// وسم «تقديري» الصغير بجانب الأرقام المشتقة (9.4).
class EstimatedTag extends StatelessWidget {
  const EstimatedTag({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: p.hairline),
        borderRadius: BorderRadius.circular(MizanRadii.pill),
      ),
      child: Text('تقديري', style: TextStyle(color: p.faint, fontSize: 11)),
    );
  }
}
