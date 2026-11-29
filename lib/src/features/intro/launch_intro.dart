import 'dart:math' as math;

import '../../core/ui_lang.dart';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../auth/login_screen.dart' show GoldRibbonPainter;

/// افتتاحية الإطلاق: جنيه ذهب يسقط ويلف ويستقر وعليه «ميزان»، ثم يظهر الاسم.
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
                              painter: _CoinDropPainter(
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

/// افتتاحية الجنيه الذهب: يسقط من فوق وهو يلف حول محوره الرأسي، يرتد ارتدادة صغيرة
/// ويستقر مستويًا وعليه «ميزان». الدوران مجسَّم بتضييق عرض القرص بجيب التمام،
/// والنص على وجه القرص مسطح تمامًا وغير مائل عند الاستقرار (يُضغط أفقيًا فقط أثناء اللف).
/// رسم متجهي بلا أصول، وكل الألوان من الرموز المعتمدة.
class _CoinDropPainter extends CustomPainter {
  _CoinDropPainter({
    required this.t,
    required this.gold,
    required this.goldBright,
    required this.goldDeep,
    required this.bg,
  });

  final double t;
  final Color gold, goldBright, goldDeep, bg;

  static const double _r = 64;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final groundY = size.height * 0.62;
    // الارتفاع فوق الأرض (0 = ملامس) والزاوية حسب مرحلة الحركة.
    double lift;
    double angle;
    if (t < 0.55) {
      final k = t / 0.55;
      lift = (1 - k * k) * 560;
      angle = 5 * 2 * math.pi * Curves.easeOut.transform(k);
    } else if (t < 0.78) {
      final k = (t - 0.55) / 0.23;
      lift = 26 * (1 - (2 * k - 1) * (2 * k - 1));
      angle = 5 * 2 * math.pi + math.sin(k * math.pi) * 0.9;
    } else {
      final k = (t - 0.78) / 0.22;
      lift = 0;
      angle = 5 * 2 * math.pi + math.sin(k * math.pi * 3) * 0.25 * (1 - k);
    }
    final cy = groundY - _r - lift;
    final w = _r * math.cos(angle);
    final aw = w.abs().clamp(2.0, _r);
    // ظل أرضي: أصغر وأخف كلما ارتفع القرص.
    final near = (1 - (lift / 560)).clamp(0.0, 1.0);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, groundY + 6), width: 150 * (0.45 + 0.55 * near) * (0.5 + 0.5 * (aw / _r)), height: 16 * (0.4 + 0.6 * near)),
      Paint()
        ..color = const Color(0xFF000000).withValues(alpha: 0.10 + 0.14 * near)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    if (cy + _r < -40) return;
    // حافة القرص (سُمك): قرص أغمق مزاح قليلًا.
    const edge = 7.0;
    final rimRect = Rect.fromCenter(center: Offset(cx + (w >= 0 ? 1 : -1) * 0, cy + edge * 0.5), width: aw * 2 + 3, height: _r * 2);
    canvas.drawOval(rimRect, Paint()..color = goldDeep);
    final faceRect = Rect.fromCenter(center: Offset(cx, cy - edge * 0.25), width: aw * 2, height: _r * 2);
    final front = w >= 0;
    canvas.drawOval(
      faceRect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.5),
          radius: 1.1,
          colors: [goldBright, gold, goldDeep],
          stops: const [0.0, 0.6, 1.0],
        ).createShader(faceRect),
    );
    // حلقة داخلية.
    canvas.drawOval(
      Rect.fromCenter(center: faceRect.center, width: aw * 2 * 0.82, height: _r * 2 * 0.82),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = goldDeep.withValues(alpha: 0.75),
    );
    // النقش: «ميزان» على الوجه الأمامي، ونجمة بسيطة على الخلفي. الضغط الأفقي فقط، بلا ميل.
    canvas.save();
    canvas.translate(faceRect.center.dx, faceRect.center.dy);
    canvas.scale(math.max(aw / _r, 0.02), 1);
    if (front) {
      final tp = TextPainter(
        text: TextSpan(
          text: tr('ميزان', 'Mizan'),
          style: TextStyle(fontFamily: 'IBMPlexSansArabic', fontSize: 30, fontWeight: FontWeight.w600, color: goldDeep, height: 1.1),
        ),
        textDirection: TextDirection.rtl,
      )..layout();
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    } else {
      final star = Path();
      for (var i = 0; i < 10; i++) {
        final rr = i.isEven ? 22.0 : 9.0;
        final a = -math.pi / 2 + i * math.pi / 5;
        final pt = Offset(rr * math.cos(a), rr * math.sin(a));
        i == 0 ? star.moveTo(pt.dx, pt.dy) : star.lineTo(pt.dx, pt.dy);
      }
      star.close();
      canvas.drawPath(star, Paint()..color = goldDeep);
    }
    canvas.restore();
    // لمعة على الحافة العلوية اليسرى.
    canvas.drawArc(
      Rect.fromCenter(center: faceRect.center, width: aw * 2 * 0.92, height: _r * 2 * 0.92),
      math.pi * 1.1,
      math.pi * 0.35,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_CoinDropPainter old) => old.t != t || old.gold != gold || old.goldDeep != goldDeep || old.goldBright != goldBright;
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
