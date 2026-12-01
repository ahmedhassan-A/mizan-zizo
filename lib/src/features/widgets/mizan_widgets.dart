import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/core/clock.dart';
import '../../../l10n/strings_ext.dart';
import 'package:decimal/decimal.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/numfmt.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// شارة التغير: سهم دائمًا مع اللون (5.3: لا لون وحده يحمل معنى).
/// ممنوع طباعة «0.00%» كاتجاه: ما يُقرب إلى صفر عند دقّة العرض (خانتان) يُعرض
/// محايدًا — سهم مسطّح ولون باهت وبلا إشارة (9.8). عرض فقط؛ القيمة الخام لا تتغير.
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
    final ds = MizanFormat.displaySign(v, decimals: 2);
    final Color color;
    final IconData arrow;
    if (ds > 0) {
      color = p.up;
      arrow = Icons.arrow_drop_up;
    } else if (ds < 0) {
      color = p.down;
      arrow = Icons.arrow_drop_down;
    } else {
      color = p.faint; // باهت للصفر المعروض (صفر حقيقي أو أدنى من دقّة العرض)
      arrow = Icons.remove;
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      children: [
        Icon(arrow, color: color, size: 20),
        Text(
          ds == 0 ? format.percent(v.abs()) : format.percent(v, alwaysSign: true),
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
  const StampBadge({super.key, required this.stamp, this.stale, this.capturedAt, this.fxAsOf, this.onTap});

  final SourceStamp stamp;
  final StaleLevel? stale;
  final DateTime? capturedAt;

  /// تاريخ سعر الصرف المرجعي (يومي): يُعرض منفصلًا حتى لا يوحي وقت المعدن بحداثة الصرف.
  final DateTime? fxAsOf;
  final VoidCallback? onTap;

  String _label(BuildContext context) => switch (stamp) {
        SourceStamp.global => context.t.stampGlobal,
        SourceStamp.local => context.t.stampLocal,
        SourceStamp.demo => context.t.stampDemo,
      };

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final showStale = stale != null && stale != StaleLevel.fresh;
    return InkWell(
      onTap: onTap ?? () => showStampSheet(context, stamp: stamp, stale: stale, capturedAt: capturedAt, fxAsOf: fxAsOf),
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
          Text(_label(context), style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          if (showStale) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: p.warn.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(MizanRadii.pill),
              ),
              child: Text(
                stale == StaleLevel.outdated ? context.t.staleOutdated : context.t.staleLate,
                style: TextStyle(color: p.warn, fontSize: MizanType.s12),
              ),
            ),
          ],
          if (capturedAt != null) ...[
            const SizedBox(width: 6),
            Text(
              ageLabel(capturedAt!, mizanNow()),
              style: TextStyle(color: p.faint, fontSize: MizanType.s12),
            ),
          ],
          if (fxAsOf != null && stamp == SourceStamp.global) ...[
            const SizedBox(width: 6),
            Text(
              context.t.fxDaily('${fxAsOf!.year}/${fxAsOf!.month.toString().padLeft(2, '0')}/${fxAsOf!.day.toString().padLeft(2, '0')}'),
              style: TextStyle(color: p.faint, fontSize: MizanType.s12),
            ),
          ],
        ],
      ),
    );
  }
}

/// شرح ختم المصدر (7.1/StampSheet): يوضح معنى الختم والقِدم بلا ادعاء مصدر محلي.
Future<void> showStampSheet(BuildContext context,
    {required SourceStamp stamp, StaleLevel? stale, DateTime? capturedAt, DateTime? fxAsOf}) {
  final p = context.palette;
  final what = switch (stamp) {
    SourceStamp.global =>
      context.t.whatGlobal,
    SourceStamp.local => context.t.whatLocal,
    SourceStamp.demo => context.t.whatDemo,
  };
  final fresh = capturedAt == null ? null : context.t.lastUpdate(ageLabel(capturedAt, mizanNow()));
  final staleLine = (stale == null || stale == StaleLevel.fresh)
      ? null
      : (stale == StaleLevel.outdated
          ? context.t.staleOutdatedLine
          : context.t.staleLateLine);
  final fx = (fxAsOf != null && stamp == SourceStamp.global)
      ? context.t.fxDailyLine
      : null;
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
    context: context,
    backgroundColor: p.surface,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.t.priceSource, style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: MizanSpacing.x3),
            for (final line in [what, ?fresh, ?staleLine, ?fx])
              Padding(
                padding: const EdgeInsets.only(bottom: MizanSpacing.x2),
                child: Text(line, style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.6)),
              ),
          ],
        ),
      ),
    ),
  );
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
      child: Text(context.t.estimatedTag, style: TextStyle(color: p.faint, fontSize: 11)),
    );
  }
}

/// حالة التحميل (5.10): كتل هيكلية بدل دائرة انتظار، بلا حركة (آمن لتقليل الحركة)،
/// وقارئ الشاشة يسمع «بيحمّل».
class SkeletonBlocks extends StatelessWidget {
  const SkeletonBlocks({super.key, this.heights = const [160, 72, 72, 72]});

  final List<double> heights;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: tr('بيحمّل', 'Loading'),
      liveRegion: true,
      child: ExcludeSemantics(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(MizanSpacing.x4),
          children: [
            for (final h in heights)
              Container(
                height: h,
                margin: const EdgeInsets.only(bottom: MizanSpacing.x3),
                decoration: BoxDecoration(
                  color: Color.alphaBlend(p.text.withValues(alpha: 0.10), p.surface2),
                  border: Border.all(color: p.hairline),
                  borderRadius: BorderRadius.circular(MizanRadii.md),
                ),
              ),
          ],
        ),
      ),
    );
  }
}


/// كتلة تحميل واحدة غير قابلة للتمرير للاستخدام داخل عمود أو ورقة (5.10): بلا حركة، وقارئ الشاشة يسمع «بيحمّل».
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.height = 72});

  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: tr('بيحمّل', 'Loading'),
      liveRegion: true,
      child: ExcludeSemantics(
        child: Container(
          height: height,
          decoration: BoxDecoration(color: Color.alphaBlend(p.text.withValues(alpha: 0.10), p.surface2), border: Border.all(color: p.hairline), borderRadius: BorderRadius.circular(MizanRadii.md)),
        ),
      ),
    );
  }
}


/// أقصى عرض للمحتوى على الشاشات العريضة (768 فما فوق): يبقى تخطيط الموبايل المعتمد
/// متمركزًا بدل التمدد. على الموبايل لا يغيّر شيئًا. تعليق التصميم: 600 نقطة منطقية.
const double kMaxContentWidth = 600;

class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: kMaxContentWidth), child: child),
      ),
    );
  }
}


/// سطح اللوحة الموحّد (مرجع «Ember»): رمادي فحمي بتدرج رأسي خفيف وحد رفيع، لكل اللوحات الرئيسية.
BoxDecoration mizanPanelDecoration(MizanPalette p) => BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color.alphaBlend(const Color(0x14FFFFFF), p.surface), p.surface],
      ),
      borderRadius: BorderRadius.circular(MizanRadii.lg),
      border: Border.all(color: p.hairline),
      // عمق: ظل ساقط ناعم يرفع اللوحة عن الخلفية (أخف في الوضع الفاتح).
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF000000).withValues(alpha: p.surface.computeLuminance() < 0.2 ? 0.50 : 0.05),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
        // ظل تلامس ضيق تحت الحافة السفلية: يعطي اللوحة سمكًا (extrusion) لا مجرد ظل منتشر.
        BoxShadow(
          color: const Color(0xFF000000).withValues(alpha: p.surface.computeLuminance() < 0.2 ? 0.55 : 0.0),
          blurRadius: 2,
          offset: const Offset(0, 3),
        ),
      ],
    );

/// لوحة بعمق حقيقي: طبقتان خلفيتان مكدستان (أضيق وأغمق) تظهران تحت اللوحة،
/// وحافة علوية مضيئة. ثابتة بالكامل (بلا حركة) فلا تتأثر بتقليل الحركة، والنص
/// فوقها مسطح بلا ميل، ومتماثلة أفقيًا فتعمل كما هي في RTL.
class MizanLayeredPanel extends StatelessWidget {
  const MizanLayeredPanel({super.key, required this.child});

  final Widget child;

  // الطبقات الخلفية تظهر تحت اللوحة دون أن تزيد ارتفاع التخطيط (تقع داخل المسافة
  // الفاصلة التي بعدها)، فلا تدفع ما تحتها.
  static const double _stackDepth = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final r = BorderRadius.circular(MizanRadii.lg);
    // الوضع الفاتح: لوحة نظيفة بظل واحد ناعم؛ الطبقات الخلفية المكدسة كانت تبدو حوافّ متسخة على الكريمي.
    if (p.surface.computeLuminance() >= 0.2) {
      return DecoratedBox(decoration: mizanPanelDecoration(p), child: SizedBox(width: double.infinity, child: child));
    }
    Widget layer(double inset, double top, double bottom, double shade) => Positioned(
          left: inset,
          right: inset,
          top: top,
          bottom: bottom,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: r,
              color: Color.alphaBlend(Color(0xFF000000).withValues(alpha: shade), p.surface),
              border: Border.all(color: p.hairline),
            ),
          ),
        );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        layer(24, 24, -10, p.surface.computeLuminance() < 0.2 ? 0.40 : 0.04),
        layer(12, 12, -5, p.surface.computeLuminance() < 0.2 ? 0.22 : 0.025),
        Padding(
          padding: const EdgeInsets.only(bottom: _stackDepth),
          child: Stack(
            children: [
              DecoratedBox(decoration: mizanPanelDecoration(p), child: SizedBox(width: double.infinity, child: child)),
              // حافة علوية مضيئة (bevel).
              Positioned(
                left: MizanRadii.lg,
                right: MizanRadii.lg,
                top: 0.5,
                height: 1,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [
                        const Color(0x00FFFFFF),
                        const Color(0xFFFFFFFF).withValues(alpha: p.surface.computeLuminance() < 0.2 ? 0.28 : 0.0),
                        const Color(0x00FFFFFF),
                      ]),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// بطاقة بسطح اللوحة الموحّد (بديل Card): تدرج فحمي وحد رفيع ونصف قطر lg، بلا هامش، والحبر يُقص داخل الزوايا.
class MizanCard extends StatelessWidget {
  const MizanCard({super.key, required this.child, this.clipBehavior = Clip.antiAlias, this.margin = EdgeInsets.zero});

  final Widget child;
  final Clip clipBehavior;

  /// الهامش الخارجي (Card كان يعطي 4dp افتراضيًّا؛ هنا الصفر ما لم يُطلب).
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) => Semantics(
        container: true, // نفس تجميع قارئ الشاشة الذي كان يعطيه Card
        child: Padding(
          padding: margin,
          child: DecoratedBox(
            decoration: mizanPanelDecoration(context.palette),
            child: Material(
              type: MaterialType.transparency,
              clipBehavior: clipBehavior,
              borderRadius: BorderRadius.circular(MizanRadii.lg),
              child: child,
            ),
          ),
        ),
      );
}


/// أخدود نحيت أسفل الصف: خط داكن فوقه خيط لمعان رفيع. يرسم فوق الصف بلا أي حجم إضافي
/// (لا يغيّر التخطيط) ولا يلمس النص؛ الصف الأخير في القائمة لا يحتاجه لكنه غير مؤذٍ.
class MizanRowGroove extends StatelessWidget {
  const MizanRowGroove({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(foregroundPainter: _GroovePainter(context.palette.surface.computeLuminance() < 0.2), child: child);
}

class _GroovePainter extends CustomPainter {
  _GroovePainter(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 1;
    canvas.drawLine(Offset(16, y - 0.5), Offset(size.width - 16, y - 0.5), Paint()..color = Color(dark ? 0x40000000 : 0x1F2A2618)..strokeWidth = 1);
    if (dark) canvas.drawLine(Offset(16, y + 0.5), Offset(size.width - 16, y + 0.5), Paint()..color = const Color(0x10FFFFFF)..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_GroovePainter old) => old.dark != dark;
}
