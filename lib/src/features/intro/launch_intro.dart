import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// افتتاحية الإطلاق: ميزان ذهبي يدخل مائلًا ويستوي، ثم يظهر الاسم.
/// خفيفة بالكامل (رسم متجهي بلا أصول)، لا تؤخر جاهزية التطبيق — تُرسم فوقه
/// وهو جاهز تحتها، ولمسة واحدة تتخطاها. من يفضّل تقليل الحركة لا يراها أصلًا.
class LaunchIntro extends StatefulWidget {
  const LaunchIntro({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<LaunchIntro> createState() => _LaunchIntroState();
}

class _LaunchIntroState extends State<LaunchIntro> with SingleTickerProviderStateMixin {
  static const Duration _duration = Duration(milliseconds: 1600);

  late final AnimationController _controller;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.of(context);
    // تقليل الحركة (12.5): لا حركة إطلاقًا — نتخطى فورًا قبل بدء أي إطار متحرك.
    if (media.disableAnimations || media.accessibleNavigation) {
      _finish();
      return;
    }
    if (_controller.status == AnimationStatus.dismissed) {
      _controller.forward().whenComplete(_finish);
    }
  }

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    if (_finished) return const SizedBox.shrink();
    return Semantics(
      label: 'افتتاحية ميزان، المس للتخطي',
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final exit = 1.0 - const Interval(0.85, 1.0).transform(t);
            return Opacity(
              opacity: exit,
              child: ColoredBox(
                color: p.bg,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 220,
                        height: 200,
                        child: CustomPaint(painter: _BalancePainter(t: t, gold: p.gold, goldDeep: p.goldDeep)),
                      ),
                      const SizedBox(height: 12),
                      Opacity(
                        opacity: const Interval(0.45, 0.72, curve: Curves.easeOut).transform(t),
                        child: Text(
                          'ميزان',
                          style: TextStyle(
                            color: p.text,
                            fontSize: 40,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// يرسم الميزان: عمود وقاعدة، عارضة تتأرجح حتى تستوي، وكفّتان معلّقتان.
/// الإحساس بالعمق من تدرّج ذهبي وظل ناعم وتوازٍ خفيف في القاعدة — بلا مكتبات ثلاثية الأبعاد.
class _BalancePainter extends CustomPainter {
  _BalancePainter({required this.t, required this.gold, required this.goldDeep});

  final double t;
  final Color gold;
  final Color goldDeep;

  @override
  void paint(Canvas canvas, Size size) {
    final entrance = Curves.easeOut.transform(const Interval(0.0, 0.28).transform(t));
    if (entrance <= 0) return;
    final cx = size.width / 2;
    final baseY = size.height - 18;
    // ارتفاع الدخول: الميزان يصعد من أسفل قليلًا مع ظهوره.
    final rise = (1 - entrance) * 40;
    final opacity = entrance;

    final goldPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [gold.withValues(alpha: opacity), goldDeep.withValues(alpha: opacity)],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    final glowPaint = Paint()
      ..color = gold.withValues(alpha: 0.18 * opacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12);

    // العارضة: تبدأ مائلة ١٢ درجة وتتأرجح بتخميد حتى تستوي عند 0.7.
    final settle = (t / 0.7).clamp(0.0, 1.0);
    final angle = (1 - settle) * 12 * math.pi / 180 * math.cos(3 * math.pi * t);

    canvas.save();
    canvas.translate(cx, baseY + rise);

    // القاعدة: شبه منحرف خفيف يوحي بالعمق.
    final base = Path()
      ..moveTo(-26, 0)
      ..lineTo(26, 0)
      ..lineTo(18, -10)
      ..lineTo(-18, -10)
      ..close();
    canvas.drawPath(base.shift(const Offset(1.5, 1.5)), glowPaint);
    canvas.drawPath(base, goldPaint);

    // العمود.
    final pillar = Rect.fromLTWH(-3.5, -118, 7, 112);
    canvas.drawRect(pillar.shift(const Offset(1.5, 1.5)), glowPaint);
    canvas.drawRect(pillar, goldPaint);

    // رأس العمود (مفصل العارضة).
    canvas.drawCircle(const Offset(0, -122), 6, goldPaint);

    // مجموعة العارضة والكفّتين تدور حول المفصل.
    canvas.save();
    canvas.translate(0, -122);
    canvas.rotate(angle);

    final beam = RRect.fromRectAndRadius(const Rect.fromLTWH(-92, -3.5, 184, 7), const Radius.circular(3.5));
    canvas.drawRRect(beam.shift(const Offset(1.5, 1.5)), glowPaint);
    canvas.drawRRect(beam, goldPaint);

    // الكفّتان: خيطان وطبقان مقعّران — تبقى كل كفّة رأسية بالجاذبية مهما مالت العارضة.
    for (final side in [-1.0, 1.0]) {
      final x = 84 * side;
      canvas.save();
      canvas.translate(x, 0);
      canvas.rotate(-angle);
      final thread = Paint()
        ..color = gold.withValues(alpha: 0.85 * opacity)
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset.zero, const Offset(0, 34), thread);
      final pan = Path()
        ..moveTo(-20, 34)
        ..quadraticBezierTo(0, 52, 20, 34);
      canvas.drawPath(pan, Paint()
        ..color = gold.withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round);
      canvas.restore();
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BalancePainter old) => old.t != t;
}
