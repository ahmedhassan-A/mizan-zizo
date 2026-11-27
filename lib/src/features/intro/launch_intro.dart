import 'dart:math' as math;

import '../../core/ui_lang.dart';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../auth/login_screen.dart' show GoldRibbonPainter;

/// افتتاحية الإطلاق: ميزان ذهبي يدخل مائلًا ويستوي، ثم يظهر الاسم.
/// خفيفة بالكامل (رسم متجهي بلا أصول)، لا تؤخر جاهزية التطبيق — تُرسم فوقه
/// وهو جاهز تحتها، ولمسة واحدة تتخطاها. من يفضّل تقليل الحركة لا يراها أصلًا.
class LaunchIntro extends StatefulWidget {
  const LaunchIntro({super.key, required this.onDone});

  final VoidCallback onDone;

  /// مهلة قبل بدء الحركة (بعد إطارين مرسومين) كي لا تضيع الحركة في إطارات الإقلاع الثقيلة.
  /// الاختبارات تضبطها على صفر فتبدأ فورًا كما كانت.
  static Duration startDelay = const Duration(milliseconds: 250);

  @override
  State<LaunchIntro> createState() => _LaunchIntroState();
}

class _LaunchIntroState extends State<LaunchIntro>
    with SingleTickerProviderStateMixin {
  static const Duration _duration = Duration(milliseconds: 2600);

  late final AnimationController _controller;
  bool _finished = false;
  bool _scheduled = false;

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
    if (_controller.status == AnimationStatus.dismissed &&
        LaunchIntro.startDelay == Duration.zero) {
      _controller.forward().whenComplete(_finish);
    } else if (_controller.status == AnimationStatus.dismissed && !_scheduled) {
      _scheduled = true;
      // لا نبدأ الحركة أثناء بناء أول شاشات التطبيق تحتها (إطارات الإقلاع الثقيلة كانت تستهلك الحركة كلها):
      // ننتظر إطارين مرسومين ثم لحظة قصيرة، فتجري الافتتاحية على إطارات سلسة.
      WidgetsBinding.instance.endOfFrame
          .then((_) => WidgetsBinding.instance.endOfFrame)
          .then((_) => Future<void>.delayed(LaunchIntro.startDelay))
          .then((_) {
            if (mounted && !_finished) {
              _controller.forward().whenComplete(_finish);
            }
          });
    }
  }

  void _finish() {
    if (_finished || !mounted) return;
    _finished = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onDone();
    });
    // addPostFrameCallback لا يجدول إطارًا بنفسه؛ بدون هذا يعتمد إنهاء
    // الافتتاحية على حركة أخرى تحته فتتأخر أو لا تُغلق أصلًا (12.5).
    WidgetsBinding.instance.scheduleFrame();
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
      label: tr('افتتاحية ميزان، المس للتخطي', 'Mizan intro, tap to skip'),
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final exit = 1.0 - const Interval(0.9, 1.0).transform(t);
            final bt = (t / 0.62).clamp(
              0.0,
              1.0,
            ); // الميزان يستوي في أول 62% ثم يبقى للّمعة والاسم
            return Opacity(
              opacity: exit,
              child: ColoredBox(
                color: p.bg,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // خلفية الشرائط الذهبية تظهر تدريجيًا ببطء، ثم تتحرك.
                    ExcludeSemantics(
                      child: Opacity(
                        opacity:
                            Curves.easeOut.transform(
                              const Interval(0.0, 0.5).transform(t),
                            ) *
                            0.9,
                        child: CustomPaint(
                          painter: GoldRibbonPainter(0.1 + t * 0.35),
                        ),
                      ),
                    ),
                    // تعتيم الأطراف (فينيت) يركّز النظر على الميزان.
                    ExcludeSemantics(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 0.95,
                            colors: [
                              const Color(0x00000000),
                              p.bg.withValues(alpha: 0.82),
                            ],
                            stops: const [0.45, 1.0],
                          ),
                        ),
                      ),
                    ),
                    // غبار ذهبي يلمع حول الميزان.
                    ExcludeSemantics(
                      child: CustomPaint(
                        painter: _GlintPainter(t: t, color: p.goldBright),
                      ),
                    ),
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 220,
                            height: 200,
                            child: CustomPaint(
                              painter: _BalancePainter(
                                t: bt,
                                gold: p.gold,
                                goldBright: p.goldBright,
                                goldDeep: p.goldDeep,
                                bg: p.bg,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _Wordmark(t: t, gold: p.gold, bright: p.goldBright),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// يرسم الميزان بحجم وعمق حقيقيين: وجهان لكل جزء (جانب داكن وأمامي متدرّج)،
/// إضاءة من أعلى اليمين (لمعة على الحواف المقابلة)، ظل أرضي يتنفس مع الارتفاع،
/// وتوهّج خلف المفصل. الدخول يدور قليلًا حول المحور الرأسي بمنظور خفيف.
/// كل الألوان من الرموز المعتمدة فقط، وبلا مكتبات ثلاثية الأبعاد.
class _BalancePainter extends CustomPainter {
  _BalancePainter({
    required this.t,
    required this.gold,
    required this.goldBright,
    required this.goldDeep,
    required this.bg,
  });

  final double t;
  final Color gold;
  final Color goldBright;
  final Color goldDeep;
  final Color bg;

  static const Offset _depth = Offset(
    4.5,
    5.5,
  ); // إزاحة الوجه الجانبي نحو أسفل اليسار

  Paint _face(Rect bounds, double opacity) => Paint()
    ..shader = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        goldBright.withValues(alpha: opacity),
        gold.withValues(alpha: opacity),
        goldDeep.withValues(alpha: opacity),
      ],
      stops: const [0.0, 0.45, 1.0],
    ).createShader(bounds);

  Paint get _sidePaint => Paint()..color = goldDeep.withValues(alpha: 0.95);

  @override
  void paint(Canvas canvas, Size size) {
    final entrance = Curves.easeOutCubic.transform(
      const Interval(0.0, 0.3).transform(t),
    );
    if (entrance <= 0) return;
    final cx = size.width / 2;
    final baseY = size.height - 14;
    final rise = (1 - entrance) * 46;
    final opacity = entrance;

    // العارضة: تبدأ مائلة ١٢ درجة وتتأرجح بتخميد حتى تستوي عند 0.7.
    final settle = (t / 0.7).clamp(0.0, 1.0);
    final angle = (1 - settle) * 12 * math.pi / 180 * math.cos(3 * math.pi * t);
    // دوران دخول حول المحور الرأسي بمنظور خفيف: من ٢٠ درجة إلى صفر.
    final tiltY =
        (1 - Curves.easeOut.transform((t / 0.38).clamp(0.0, 1.0))) * -0.35;

    canvas.save();
    canvas.translate(cx, baseY + rise);
    if (tiltY != 0) {
      final m = Matrix4.identity()
        ..setEntry(3, 2, 0.0012)
        ..rotateY(tiltY);
      canvas.transform(m.storage);
    }

    // ظل أرضي ناعم تحت القاعدة يخفت كلما ارتفع الميزان.
    final shadowAlpha = 0.5 * opacity * (1 - (rise / 60).clamp(0.0, 1.0));
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 8), width: 128, height: 15),
      Paint()
        ..color = bg.withValues(alpha: shadowAlpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );

    // توهّج الإضاءة خلف المفصل.
    canvas.drawCircle(
      const Offset(0, -122),
      88,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                gold.withValues(alpha: 0.16 * opacity),
                gold.withValues(alpha: 0.0),
              ],
            ).createShader(
              Rect.fromCircle(center: const Offset(0, -122), radius: 88),
            ),
    );

    // القاعدة: طبقتان بوجهين — سطح علوي مائل مضاء وواجهة أمامية أغمق.
    final baseTop = Path()
      ..moveTo(-30, -14)
      ..lineTo(30, -14)
      ..lineTo(20, -24)
      ..lineTo(-20, -24)
      ..close();
    final baseFront = Path()
      ..moveTo(-30, -14)
      ..lineTo(30, -14)
      ..lineTo(30, 0)
      ..lineTo(-30, 0)
      ..close();
    canvas.drawPath(baseTop.shift(_depth), _sidePaint);
    canvas.drawPath(baseFront.shift(_depth), _sidePaint);
    canvas.drawPath(
      baseFront,
      Paint()..color = goldDeep.withValues(alpha: opacity),
    );
    canvas.drawPath(
      baseTop,
      _face(const Rect.fromLTWH(-30, -24, 60, 12), opacity),
    );
    // لمعة حافة القاعدة العليا (جهة الضوء).
    canvas.drawLine(
      const Offset(-19, -23),
      const Offset(19, -23),
      Paint()
        ..color = goldBright.withValues(alpha: 0.9 * opacity)
        ..strokeWidth = 1.4,
    );

    // العمود: وجه جانبي ثم أمامي متدرّج، وحافة مضيئة يمينًا.
    const pillar = Rect.fromLTWH(-5, -120, 10, 98);
    canvas.drawRect(pillar.shift(_depth), _sidePaint);
    canvas.drawRect(pillar, _face(pillar, opacity));
    canvas.drawLine(
      const Offset(4.2, -118),
      const Offset(4.2, -26),
      Paint()
        ..color = goldBright.withValues(alpha: 0.65 * opacity)
        ..strokeWidth = 1.2,
    );

    // المفصل: كرة بتدرّج قطري يوحي بالكروية، ولمعة صغيرة أعلى يمينه.
    const pivot = Offset(0, -124);
    canvas.drawCircle(pivot + _depth, 7.5, _sidePaint);
    canvas.drawCircle(
      pivot,
      7.5,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0.45, -0.45),
          radius: 1.1,
          colors: [
            goldBright.withValues(alpha: opacity),
            gold.withValues(alpha: opacity),
            goldDeep.withValues(alpha: opacity),
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromCircle(center: pivot, radius: 7.5)),
    );
    canvas.drawCircle(
      pivot + const Offset(2.6, -2.6),
      1.6,
      Paint()..color = goldBright.withValues(alpha: opacity),
    );

    // مجموعة العارضة والكفّتين تدور حول المفصل.
    canvas.save();
    canvas.translate(0, -124);
    canvas.rotate(angle);

    const beam = Rect.fromLTWH(-94, -4.5, 188, 9);
    final beamR = RRect.fromRectAndRadius(beam, const Radius.circular(4.5));
    canvas.drawRRect(beamR.shift(_depth), _sidePaint);
    canvas.drawRRect(beamR, _face(beam, opacity));
    canvas.drawLine(
      const Offset(-88, -3.2),
      const Offset(88, -3.2),
      Paint()
        ..color = goldBright.withValues(alpha: 0.55 * opacity)
        ..strokeWidth = 1.1,
    );

    // الكفّتان: طبق مقعّر بحجم — حافة مضيئة وجسم متدرّج وداخل أغمق،
    // وتبقى كل كفّة رأسية بالجاذبية مهما مالت العارضة.
    for (final side in [-1.0, 1.0]) {
      final x = 86 * side;
      canvas.save();
      canvas.translate(x, 0);
      canvas.rotate(-angle);
      final thread = Paint()
        ..color = goldBright.withValues(alpha: 0.85 * opacity)
        ..strokeWidth = 1.6;
      canvas.drawLine(Offset.zero, const Offset(0, 32), thread);
      // جسم الطبق (مملوء بتدرّج) فوق حوض داكن يوحي بالتقعر.
      final bowl = Path()
        ..moveTo(-21, 32)
        ..quadraticBezierTo(0, 54, 21, 32)
        ..close();
      canvas.drawPath(bowl.shift(const Offset(2.5, 3)), _sidePaint);
      canvas.drawPath(
        bowl,
        _face(const Rect.fromLTWH(-21, 32, 42, 20), opacity),
      );
      canvas.drawPath(
        Path()
          ..moveTo(-14, 33.5)
          ..quadraticBezierTo(0, 46, 14, 33.5)
          ..close(),
        Paint()..color = goldDeep.withValues(alpha: 0.8 * opacity),
      );
      // الحافة المضيئة للطبق.
      canvas.drawPath(
        Path()
          ..moveTo(-21, 32)
          ..quadraticBezierTo(0, 54, 21, 32),
        Paint()
          ..color = goldBright.withValues(alpha: 0.7 * opacity)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
      canvas.restore();
    }
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BalancePainter old) => old.t != t;
}

/// الاسم: يظهر بنعومة ثم يمرّ عليه شعاع ضوء ذهبي مرة واحدة (تلوين فقط، النص مسطّح بلا ميل).
class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.t, required this.gold, required this.bright});
  final double t;
  final Color gold;
  final Color bright;

  @override
  Widget build(BuildContext context) {
    final show = const Interval(0.5, 0.68, curve: Curves.easeOut).transform(t);
    final sweep = const Interval(
      0.66,
      0.9,
      curve: Curves.easeInOut,
    ).transform(t);
    return Opacity(
      opacity: show,
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => LinearGradient(
          colors: [
            gold,
            gold,
            bright,
            const Color(0xFFFFF4C8),
            bright,
            gold,
            gold,
          ],
          stops: [
            0,
            (sweep - 0.28).clamp(0.0, 1.0),
            (sweep - 0.1).clamp(0.0, 1.0),
            sweep.clamp(0.0, 1.0),
            (sweep + 0.1).clamp(0.0, 1.0),
            (sweep + 0.28).clamp(0.0, 1.0),
            1,
          ],
        ).createShader(r),
        child: const Text(
          'ميزان', // l10n-ok: app brand name
          style: TextStyle(
            color: Color(0xFFFFFFFF),
            fontSize: 44,
            fontWeight: FontWeight.w600,
            height: 1.2,
            letterSpacing: 1.0,
          ),
        ),
      ),
    );
  }
}

/// شرارات ذهبية ثابتة المواضع (حتمية، بلا عشوائية) تلمع وتخفت بأطوار مختلفة.
class _GlintPainter extends CustomPainter {
  _GlintPainter({required this.t, required this.color});
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height / 2 - 20;
    final fade =
        const Interval(0.2, 0.4).transform(t) *
        (1 - const Interval(0.88, 1.0).transform(t));
    if (fade <= 0) return;
    for (var i = 0; i < 22; i++) {
      final a = i * 2.399963; // الزاوية الذهبية
      final r = 70 + (i * 37 % 150) + 18 * math.sin(t * 5 + i);
      final x = cx + math.cos(a) * r * 1.1;
      final y = cy + math.sin(a) * r * 1.0 - t * 18 * (0.4 + (i % 5) * 0.15);
      final tw = (math.sin(t * 14 + i * 1.7) * 0.5 + 0.5);
      final rad = 1.2 + (i % 3) * 0.7;
      final al = fade * tw * 0.85;
      canvas.drawCircle(
        Offset(x, y),
        rad * 3.2,
        Paint()..color = color.withValues(alpha: al * 0.18),
      );
      canvas.drawCircle(
        Offset(x, y),
        rad,
        Paint()..color = color.withValues(alpha: al),
      );
    }
  }

  @override
  bool shouldRepaint(_GlintPainter old) => old.t != t;
}
