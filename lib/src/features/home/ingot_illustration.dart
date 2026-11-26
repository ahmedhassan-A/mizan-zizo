import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';

/// علامة سبائك ميزان — رسم أصيل خفيف بالفرشاة فقط (بلا أصول خارجية):
/// سبيكتان متراكبتان بأوجه ثلاثية بسيطة ودرجات من ذهب اللوحة الحالية.
/// زخرفة صرفة داخل بطاقة المحفظة، لا تحمل بيانات ولا توحي برقم.
class MizanIngotMark extends StatelessWidget {
  const MizanIngotMark({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final fallback = CustomPaint(
      size: Size.square(size),
      painter: IngotPainter(gold: p.gold),
    );
    // مجسّم ذهبي مُصيَّر محليًا (tools/render_ingots.py)، والرسم بالفرشاة بديل.
    return SizedBox.square(
      dimension: size,
      child: ExcludeSemantics(
        child: Image.asset(
          'assets/3d/ingots.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, sync) =>
              (frame == null && !sync) ? fallback : child,
          errorBuilder: (context, e, s) => fallback,
        ),
      ),
    );
  }
}

class IngotPainter extends CustomPainter {
  IngotPainter({required this.gold});

  final Color gold;

  static Color _shade(Color c, double f) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness * f).clamp(0.0, 1.0)).toColor();
  }

  static Color _lighten(Color c, double f) {
    final h = HSLColor.fromColor(c);
    return h.withLightness((h.lightness + f).clamp(0.0, 1.0)).toColor();
  }

  void _ingot(Canvas canvas, Offset center, double w, double h, double depth) {
    final bl = Offset(center.dx - w / 2, center.dy);
    final br = Offset(center.dx + w / 2, center.dy);
    final tl = Offset(center.dx - w * 0.36, center.dy - h);
    final tr = Offset(center.dx + w * 0.36, center.dy - h);
    final d = Offset(depth, -depth);
    final bounds = Rect.fromPoints(tl, br);

    // ظل ملامسة ناعم تحت السبيكة يعطي وزنًا وعمقًا.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(center.dx + depth * 0.6, center.dy + 2), width: w * 1.05, height: h * 0.34),
      Paint()
        ..color = const Color(0xFF000000).withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // الواجهة الأمامية: تدرج رأسي مع لمعة أفقية معدنية.
    final front = Path()
      ..moveTo(bl.dx, bl.dy)
      ..lineTo(br.dx, br.dy)
      ..lineTo(tr.dx, tr.dy)
      ..lineTo(tl.dx, tl.dy)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [_shade(gold, 0.50), _shade(gold, 0.86), _lighten(gold, 0.04)],
          stops: const [0, 0.6, 1],
        ).createShader(bounds),
    );
    canvas.save();
    canvas.clipPath(front);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          colors: [
            const Color(0x00FFFFFF),
            _lighten(gold, 0.28).withValues(alpha: 0.38),
            const Color(0x00FFFFFF),
          ],
          stops: const [0.18, 0.38, 0.58],
        ).createShader(bounds),
    );
    canvas.restore();

    // لوحة منقوشة غائرة على الواجهة.
    final inset = Path()
      ..moveTo(bl.dx + w * 0.18, bl.dy - h * 0.2)
      ..lineTo(br.dx - w * 0.18, br.dy - h * 0.2)
      ..lineTo(tr.dx - w * 0.14, tr.dy + h * 0.22)
      ..lineTo(tl.dx + w * 0.14, tl.dy + h * 0.22)
      ..close();
    canvas.drawPath(
      inset,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _shade(gold, 0.40).withValues(alpha: 0.7),
    );

    // الوجه العلوي: تدرج أفتح مع حافة مضيئة.
    final top = Path()
      ..moveTo(tl.dx, tl.dy)
      ..lineTo(tr.dx, tr.dy)
      ..lineTo(tr.dx + d.dx, tr.dy + d.dy)
      ..lineTo(tl.dx + d.dx, tl.dy + d.dy)
      ..close();
    canvas.drawPath(
      top,
      Paint()
        ..shader = LinearGradient(
          colors: [_lighten(gold, 0.10), _lighten(gold, 0.26)],
        ).createShader(top.getBounds()),
    );

    // الجانب الأيمن: أغمق مع تدرج نحو الأسفل.
    final side = Path()
      ..moveTo(br.dx, br.dy)
      ..lineTo(tr.dx, tr.dy)
      ..lineTo(tr.dx + d.dx, tr.dy + d.dy)
      ..lineTo(br.dx + d.dx, br.dy + d.dy)
      ..close();
    canvas.drawPath(
      side,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_shade(gold, 0.55), _shade(gold, 0.30)],
        ).createShader(side.getBounds()),
    );

    // حواف ضوئية: أعلى الواجهة وحافة الوجه العلوي.
    canvas.drawLine(
      tl,
      tr,
      Paint()
        ..strokeWidth = 1
        ..color = _lighten(gold, 0.40).withValues(alpha: 0.85),
    );
    canvas.drawPath(
      top,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7
        ..color = _lighten(gold, 0.30).withValues(alpha: 0.5),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    // هالة خافتة جدًا خلف السبائك.
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 0.35),
          radius: 0.75,
          colors: [gold.withValues(alpha: 0.10), gold.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size),
    );
    // سبيكة سفلى عريضة وأخرى أصغر فوقها بإزاحة خفيفة.
    _ingot(canvas, Offset(cx - 2, size.height * 0.78), size.width * 0.74, size.height * 0.26, 5);
    _ingot(canvas, Offset(cx + 3, size.height * 0.48), size.width * 0.56, size.height * 0.22, 4);
  }

  @override
  bool shouldRepaint(IngotPainter oldDelegate) => oldDelegate.gold != gold;
}

/// كومة عملات ذهبية مُصيَّرة محليًا (tools/render_coin.py): زخرفة خلفية فقط،
/// بلا دلالة ولا تفاعل، وتُخفى عند تكبير الخط فوق ×1.3 كي لا تزاحم النص.
class MizanCoinsMark extends StatelessWidget {
  const MizanCoinsMark({super.key, this.size = 84, this.asset = 'assets/3d/coins.png'});

  final double size;
  final String asset;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(10) > 13.01) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, e, s) => const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// أيقونة مجسّمة صغيرة مُصيَّرة محليًا (tools/render_assets.py): زخرفة بلا دلالة (ExcludeSemantics).
/// [fallback] يُعرض أثناء التحميل أو عند الخطأ، وعند تكبير الخط فوق ×1.3 يُستعمل البديل دومًا.
class Mizan3dIcon extends StatelessWidget {
  const Mizan3dIcon({super.key, required this.name, required this.size, required this.fallback});

  final String name;
  final double size;
  final Widget fallback;

  /// اسم الأصل المناسب لرمز الأصل (ذهب/فضة/جنيه/عملة).
  static String nameForAsset(String code) {
    if (code == 'GOLD_POUND' || code == 'GOLD_OUNCE') return 'pound';
    if (code == 'GOLD_18' || code == 'GOLD_14') return 'bar18';
    if (code.startsWith('GOLD')) return 'bar24';
    if (code.startsWith('SILVER')) return 'silver';
    return 'dollar';
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.textScalerOf(context).scale(10) > 13.01) return fallback;
    return SizedBox.square(
      dimension: size,
      child: ExcludeSemantics(
        child: Image.asset(
          'assets/3d/$name.png',
          width: size,
          height: size,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, sync) => (frame == null && !sync) ? fallback : child,
          errorBuilder: (context, e, s) => fallback,
        ),
      ),
    );
  }
}
