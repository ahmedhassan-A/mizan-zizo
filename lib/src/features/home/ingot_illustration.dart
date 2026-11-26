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
    return CustomPaint(
      size: Size.square(size),
      painter: IngotPainter(gold: p.gold),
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

    // الواجهة الأمامية: شبه منحرف بتدرج رأسي.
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
          colors: [_shade(gold, 0.62), gold],
        ).createShader(Rect.fromPoints(tl, br)),
    );

    // الوجه العلوي: أفتح درجة، يقرأ كلمعة معدن.
    final top = Path()
      ..moveTo(tl.dx, tl.dy)
      ..lineTo(tr.dx, tr.dy)
      ..lineTo(tr.dx + d.dx, tr.dy + d.dy)
      ..lineTo(tl.dx + d.dx, tl.dy + d.dy)
      ..close();
    canvas.drawPath(top, Paint()..color = _lighten(gold, 0.14));

    // الجانب الأيمن: أغمق درجة لإكمال الحجم.
    final side = Path()
      ..moveTo(br.dx, br.dy)
      ..lineTo(tr.dx, tr.dy)
      ..lineTo(tr.dx + d.dx, tr.dy + d.dy)
      ..lineTo(br.dx + d.dx, br.dy + d.dy)
      ..close();
    canvas.drawPath(side, Paint()..color = _shade(gold, 0.42));

    // حافة رفيعة فوق الوجه العلوي.
    canvas.drawPath(
      top,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = _lighten(gold, 0.30).withValues(alpha: 0.55),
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
