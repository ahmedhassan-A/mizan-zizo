import 'dart:math' as math;

import '../../core/ui_lang.dart';

import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';

/// افتتاحية الإطلاق: جوهرة ذهبية تظهر وتلمع لمعة واحدة ثم يظهر الاسم.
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
                    Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 260,
                            height: 190,
                            child: CustomPaint(
                              painter: _GemPainter(
                                t: bt,
                                gold: p.gold,
                                goldBright: p.goldBright,
                                goldDeep: p.goldDeep,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          _Wordmark(t: t, gold: p.gold, bright: p.goldBright),
                          const SizedBox(height: 16),
                          _Rule(t: t, color: p.gold),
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

/// افتتاحية الجوهرة: ماسة ذهبية بأوجه مصقولة تظهر من العتمة، تلمع لمعة نجمية واحدة
/// تفتح الاسم تحتها. بلا خلفية زخرفية، رسم متجهي بلا أصول، وكل الألوان من الرموز المعتمدة.
class _GemPainter extends CustomPainter {
  _GemPainter({
    required this.t,
    required this.gold,
    required this.goldBright,
    required this.goldDeep,
  });

  final double t;
  final Color gold, goldBright, goldDeep;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final appear = Curves.easeOutCubic.transform((t / 0.45).clamp(0.0, 1.0));
    if (appear <= 0) return;
    final sc = 0.82 + 0.18 * appear;
    Offset q(double x, double y) => c + Offset(x * sc * 1.1, y * sc * 1.1);
    final g1 = q(-60, -8),
        g2 = q(60, -8),
        t1 = q(-34, -40),
        t2 = q(34, -40),
        tm = q(0, -40);
    final p1 = q(-22, -8), p2 = q(22, -8), a = q(0, 52);
    final facets = <List<Offset>>[
      [g1, t1, p1],
      [t1, tm, p1],
      [tm, p1, p2],
      [tm, t2, p2],
      [t2, g2, p2],
      [g1, p1, a],
      [p1, p2, a],
      [p2, g2, a],
    ];
    final shade = <Color>[
      Color.lerp(goldDeep, gold, 0.5)!,
      goldBright,
      Color.lerp(gold, goldBright, 0.35)!,
      goldBright,
      Color.lerp(goldDeep, gold, 0.4)!,
      goldDeep,
      gold,
      Color.lerp(goldDeep, gold, 0.3)!,
    ];
    // لمعة تعبر الأوجه واحدًا بعد واحد.
    final sweep = ((t - 0.3) / 0.35).clamp(0.0, 1.0) * (facets.length + 2) - 1;
    for (var i = 0; i < facets.length; i++) {
      final f = facets[i];
      final path = Path()
        ..moveTo(f[0].dx, f[0].dy)
        ..lineTo(f[1].dx, f[1].dy)
        ..lineTo(f[2].dx, f[2].dy)
        ..close();
      final hit = (1 - (sweep - i).abs()).clamp(0.0, 1.0);
      final col = Color.lerp(shade[i], const Color(0xFFFFF6D8), hit * 0.7)!;
      canvas.drawPath(path, Paint()..color = col.withValues(alpha: appear));
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..strokeJoin = StrokeJoin.round
          ..color = goldDeep.withValues(alpha: 0.55 * appear),
      );
    }
    // لمعة نجمية: ذراعان طويلتان ودقيقتان تنفتحان وتنطفئان.
    final fl = math.sin(((t - 0.36) / 0.3).clamp(0.0, 1.0) * math.pi);
    if (fl > 0) {
      final fc = q(-22, -26);
      final len = 96.0 * fl;
      final w = 3.2 * fl;
      final star = Paint()
        ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.92 * fl);
      for (final v in [const Offset(1, 0), const Offset(0, 1)]) {
        final n = Offset(-v.dy, v.dx);
        final path = Path()
          ..moveTo(fc.dx - v.dx * len, fc.dy - v.dy * len)
          ..quadraticBezierTo(
            fc.dx + n.dx * w,
            fc.dy + n.dy * w,
            fc.dx + v.dx * len,
            fc.dy + v.dy * len,
          )
          ..quadraticBezierTo(
            fc.dx - n.dx * w,
            fc.dy - n.dy * w,
            fc.dx - v.dx * len,
            fc.dy - v.dy * len,
          )
          ..close();
        canvas.drawPath(path, star);
      }
      canvas.drawCircle(
        fc,
        10 * fl,
        Paint()
          ..color = goldBright.withValues(alpha: 0.5 * fl)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
  }

  @override
  bool shouldRepaint(_GemPainter old) =>
      old.t != t ||
      old.gold != gold ||
      old.goldDeep != goldDeep ||
      old.goldBright != goldBright;
}

/// خط ذهبي رفيع يتمدد من المنتصف تحت الاسم.
class _Rule extends StatelessWidget {
  const _Rule({required this.t, required this.color});
  final double t;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final k = Curves.easeOutCubic.transform(
      const Interval(0.6, 0.92).transform(t),
    );
    return SizedBox(
      width: 180 * k,
      height: 1.2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              color.withValues(alpha: 0),
              color,
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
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
