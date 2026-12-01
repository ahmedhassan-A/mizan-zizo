import 'package:material_ui/material_ui.dart';

import '../core/ui_lang.dart';
import '../theme/tokens.dart';

/// WaveNav — الشريط السفلي بالموجة (3.2 و6.8):
/// حاوية عائمة داكنة مستديرة، خط ذهبي رفيع على الحافة، يرتفع تحت التبويب
/// النشط في «تلّة» ناعمة تنزلق بمرونة، ويُحسب موضعها من حدود العناصر الفعلية.
class WaveNav extends StatelessWidget {
  const WaveNav({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.unreadAlerts = 0,
    this.labels,
    this.mirrored = false,
  });

  /// تسميات التبويبات المترجمة بترتيب المنطق (الرئيسية أولًا)؛ null = العربية الافتراضية.
  final List<String>? labels;

  /// للغة LTR: الشريط يُرسم بهندسته RTL المعتمدة لكن بترتيب مقلوب فتظهر «الرئيسية» يسارًا.
  final bool mirrored;

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// شارة عدد غير المقروء على تبويب التنبيهات.
  final int unreadAlerts;

  /// هامش طرفي: القوس المحيط بالأيقونة النشطة يبقى كاملًا حتى في التبويب الأول والأخير (لا قص عند زوايا الكبسولة).
  static const double maxEndInset = 34;

  /// أصغر عرض لمنطقة اللمس (48).
  static const double minTap = 48;

  /// للاختبار العددي فقط: كنتور التلّة كما يرسمه [_BumpPainter].
  @visibleForTesting
  static Path contourForTest(Size size, double half, double shoulder, double labelHalf, double labelShift) =>
      _BumpPainter._contour(size, half, shoulder, labelHalf, labelShift);

  static List<({IconData icon, IconData activeIcon, String label})> get tabs => [
    (icon: Icons.home_outlined, activeIcon: Icons.home, label: tr('الرئيسية', 'Home')),
    (icon: Icons.show_chart, activeIcon: Icons.show_chart, label: tr('الأسعار', 'Prices')),
    (
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet,
      label: tr('المحفظة', 'Wallet'),
    ),
    (
      icon: Icons.notifications_outlined,
      activeIcon: Icons.notifications,
      label: tr('التنبيهات', 'Alerts'),
    ),
    (icon: Icons.more_horiz, activeIcon: Icons.more_horiz, label: tr('المزيد', 'More')),
  ];

  @override
  Widget build(BuildContext context) {
    final logical = [
      for (var k = 0; k < WaveNav.tabs.length; k++)
        (icon: WaveNav.tabs[k].icon, activeIcon: WaveNav.tabs[k].activeIcon, label: labels?[k] ?? WaveNav.tabs[k].label),
    ];
    final tabs = mirrored ? logical.reversed.toList() : logical;
    final currentIndex = mirrored ? tabs.length - 1 - this.currentIndex : this.currentIndex;
    final alertsVisual = mirrored ? tabs.length - 1 - 3 : 3;
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    // الخط الكبير يزيد ارتفاع الشريط بقدر زيادة التسمية فيبقى القوس والأيقونة والتسمية متناسبة.
    final barH =
        64 +
        (MediaQuery.textScalerOf(context).scale(12) * 1.2 - 14.4).clamp(
          0.0,
          double.infinity,
        );
    final light = Theme.of(context).brightness == Brightness.light;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          MizanSpacing.x4,
          0,
          MizanSpacing.x4,
          MizanSpacing.x2,
        ),
        child: Container(
          height: barH,
          decoration: BoxDecoration(
            // حبة مرفوعة: تدرج من أفتح قليلًا في الأعلى، وحد مضيء رفيع، وثلاث طبقات ظل.
            // داكن في الداكن؛ في الفاتح بنفس لون الواجهة (أبيض/كريمي مثل البطاقات) بطلب أحمد.
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: light
                  ? [MizanPalette.light.surface, MizanPalette.light.surface2]
                  : const [Color(0xFF1A1A1C), Color(0xFF0B0B0C)],
            ),
            border: Border.all(color: light ? MizanPalette.light.hairline : const Color(0x1FFFFFFF)),
            borderRadius: BorderRadius.circular(MizanRadii.pill),
            boxShadow: Theme.of(context).brightness == Brightness.light
                ? const [
                    BoxShadow(color: Color(0x142A2618), blurRadius: 3, offset: Offset(0, 1)),
                    BoxShadow(color: Color(0x1A2A2618), blurRadius: 16, offset: Offset(0, 6)),
                  ]
                : const [
                    BoxShadow(color: Color(0x99000000), blurRadius: 3, offset: Offset(0, 2)),
                    BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6)),
                    BoxShadow(color: Color(0x40000000), blurRadius: 32, offset: Offset(0, 14)),
                  ],
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              // الهوامش الطرفية تتقلص في الشاشة الضيقة كي لا ينزل عرض اللمس عن 48.
              final endInset =
                  ((constraints.maxWidth - tabs.length * minTap) / 2).clamp(
                    8.0,
                    maxEndInset,
                  );
              final tabWidth =
                  (constraints.maxWidth - 2 * endInset) / tabs.length;
              // تخطيط متكيّف: إن لم تتسع كل التسميات بعرض التبويب (خط كبير أو شاشة ضيقة)
              // تظهر تسمية التبويب النشط وحدها بحجمها الكامل، وتبقى تسميات الباقين
              // في Semantics (قارئ الشاشة) والأيقونات في صف واحد.
              final scaler = MediaQuery.textScalerOf(context);
              final textStyle = DefaultTextStyle.of(context).style
                  .copyWith(fontSize: 12, height: 1.2);
              double labelWidth(String l) => (TextPainter(
                text: TextSpan(text: l, style: textStyle),
                textDirection: TextDirection.rtl,
                textScaler: scaler,
                maxLines: 1,
              )..layout()).width;
              final compact = tabs.any(
                (t) => labelWidth(t.label) > tabWidth - 6,
              );
              // نصف عرض القوس: يحيط بتسمية النشط كاملة، ولا يتجاوز المتاح من طرف الشريط.
              final fromRight = endInset + tabWidth * (currentIndex + 0.5);
              final fromLeft = constraints.maxWidth - fromRight;
              final edgeRoom =
                  (fromRight < fromLeft ? fromRight : fromLeft) - 6;
              final activeLabelW = compact
                  ? labelWidth(tabs[currentIndex].label)
                        .clamp(0.0, (2 * (edgeRoom - 24)).clamp(20.0, 400.0))
                  : tabWidth;
              final half = compact
                  ? (activeLabelW / 2 + 26).clamp(
                      tabWidth * 0.74,
                      edgeRoom < tabWidth * 0.74 ? tabWidth * 0.74 : edgeRoom,
                    )
                  : (labelWidth(tabs[currentIndex].label) / 2 + 18).clamp(
                      tabWidth * 0.74,
                      tabWidth * 1.2,
                    );
              // أطول تسمية تعرّض القاعدة أكثر مما يسمح به كتف الأيقونات المجاورة: نُنزل التسمية 8 نقاط
              // (كل التبويبات بنفس الفجوة فلا تقفز الأيقونات بين التبويبات) ليتسع للكنتور أن يضيق عند الأيقونات
              // ثم يتسع حول التسمية.
              final widest = compact
                  ? tabs.map((t) => labelWidth(t.label)).reduce((a, b) => a > b ? a : b)
                  : 0.0;
              final extraGap = compact && widest / 2 + 4 > tabWidth - 16 ? 8.0 : 0.0;
              return Stack(
                children: [
                  // التلّة الذهبية المنزلقة تحت التبويب النشط.
                  AnimatedPositioned(
                    duration: reduceMotion ? Duration.zero : MizanMotion.base,
                    curve: MizanMotion.ease,
                    right:
                        endInset + tabWidth * currentIndex, // RTL: الأول يمينًا
                    bottom: 0,
                    width: tabWidth,
                    height: barH,
                    child: IgnorePointer(
                      // عرض القوس ينتقل بنعومة مع التسمية الجديدة بدل القفز (بلا حركة عند تقليل الحركة).
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: half),
                        duration:
                            reduceMotion ? Duration.zero : MizanMotion.base,
                        curve: MizanMotion.ease,
                        builder: (context, h, _) => CustomPaint(
                          painter: _BumpPainter(
                            color: light ? MizanPalette.light.gold : MizanPalette.dark.navGold,
                            half: h,
                            // أقرب حافة لأيقونة الجار تبعد tabWidth-12 عن مركز النشط؛ نترك 4 فاصلًا.
                            shoulder: compact ? tabWidth - 16 : double.infinity,
                            labelHalf: compact ? activeLabelW / 2 : 0,
                            labelShift: extraGap,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: endInset),
                    child: Row(
                      children: [
                        for (var i = 0; i < tabs.length; i++)
                          Expanded(
                            child: _WaveTab(
                              icon: i == currentIndex
                                  ? tabs[i].activeIcon
                                  : tabs[i].icon,
                              label: tabs[i].label,
                              active: i == currentIndex,
                              badgeCount: i == alertsVisual ? unreadAlerts : 0,
                              reduceMotion: reduceMotion,
                              compact: compact,
                              barH: barH,
                              tabWidth: tabWidth,
                              labelMaxWidth: activeLabelW,
                              extraGap: extraGap,
                              onTap: () => onTap(mirrored ? tabs.length - 1 - i : i),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ));
  }
}

class _WaveTab extends StatelessWidget {
  const _WaveTab({
    required this.icon,
    required this.label,
    required this.active,
    required this.badgeCount,
    required this.reduceMotion,
    required this.compact,
    required this.tabWidth,
    required this.labelMaxWidth,
    required this.extraGap,
    required this.barH,
    required this.onTap,
  });

  final bool reduceMotion;
  final bool compact;
  final double barH;
  final double tabWidth;
  final double labelMaxWidth;
  final double extraGap;
  final IconData icon;
  final String label;
  final bool active;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final navGold = light ? MizanPalette.light : MizanPalette.dark;
    final color = active ? (light ? navGold.gold : navGold.navGold) : navGold.muted;
    return Semantics(
      selected: active,
      button: true,
      // العدد الفعلي لقارئ الشاشة حتى لو الشارة المرئية «99+».
      label: badgeCount > 0
          ? '$label، ${tr('$badgeCount غير مقروء', '$badgeCount unread')}'
          : label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(MizanRadii.pill),
        child: SizedBox(
          height: barH,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedSlide(
                    offset: Offset.zero, // الأيقونة النشطة ترتفع داخل القوس
                    duration: reduceMotion ? Duration.zero : MizanMotion.base,
                    curve: MizanMotion.ease,
                    child: AnimatedScale(
                      scale: active ? 1.1 : 1.0, // النشط يكبر ~10% (6.8)
                      duration: reduceMotion ? Duration.zero : MizanMotion.fast,
                      curve: MizanMotion.ease,
                      child: Icon(icon, color: color, size: 24),
                    ),
                  ),
                  if (badgeCount > 0)
                    PositionedDirectional(
                      top: 0,
                      // الحبّة العريضة تمتد للخارج فلا تغطي الجرس كله.
                      start: badgeCount > 99 ? -16 : (badgeCount > 9 ? -10 : -6),
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0CE7A),
                          // دائرة للرقم الواحد، وحبّة للرقمين فأكثر فلا يفيض النص.
                          shape: badgeCount > 9
                              ? BoxShape.rectangle
                              : BoxShape.circle,
                          borderRadius: badgeCount > 9
                              ? BorderRadius.circular(10)
                              : null,
                          // حلقة داكنة تفصل الشارة عن الجرس الذهبي خلفها.
                          border: Border.all(color: light ? MizanPalette.light.surface : const Color(0xFF101318), width: 1.5),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          // اتجاه ثابت: لا يتحول «99+» إلى «+99» داخل سياق RTL.
                          textDirection: TextDirection.ltr,
                          textScaler: TextScaler.noScaling,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFF17140E),
                            fontSize: 10,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              SizedBox(height: 2 + extraGap),
              if (!compact || active)
                SizedBox(
                  width: tabWidth,
                  height: MediaQuery.textScalerOf(context).scale(12) * 1.2,
                  child: OverflowBox(
                    minWidth: 0,
                    maxWidth: compact ? labelMaxWidth : tabWidth,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: color,
                          fontSize: 12,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ),
                )
              else
                // نفس ارتفاع التسمية كي تبقى الأيقونات في صف واحد.
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(12) * 1.2,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// يرسم الكنتور (مرجع Ahmed: الشريط الأسود بقوس يحيط بالأيقونة النشطة): خط ذهبي رفيع على الحافة السفلية
/// يرتفع في قوس جرسي شبه كامل الارتفاع يحيط بأيقونة التبويب النشط واسمه، بتوهج ناعم وتدرج داخلي.
/// اللون ذهب ميزان لا الأحمر. الخط يمتد خارج حدود التبويب ويُقص بزوايا الكبسولة.
class _BumpPainter extends CustomPainter {
  _BumpPainter({required this.color, required this.half, required this.shoulder, required this.labelHalf, required this.labelShift});

  final Color color;
  final double half;

  /// أقصى نصف عرض للكنتور عند ارتفاع صف الأيقونات (حتى لا يلمس أيقونة الجار).
  /// التسمية الطويلة تعرّض القاعدة فقط؛ الكتف عند الأيقونات يبقى داخل هذا الحد.
  final double shoulder;

  /// نصف عرض تسمية النشط: الكنتور يجب أن يحيط بها تحت صف الأيقونات.
  final double labelHalf;

  /// إنزال التسمية الإضافي (والأيقونات ترتفع نصفه لأن المحتوى متمركز رأسيًا).
  final double labelShift;

  /// موضع x (إزاحة عن المركز) للمنحنى عند ارتفاع [y] لمنحنى بيزييه المكعب المستعمل أدناه.
  static double offsetAt(double half, double ax, double bx, double base, double top, double y) {
    double best = half;
    var bestDy = double.infinity;
    for (var i = 0; i <= 200; i++) {
      final t = i / 200;
      final u = 1 - t;
      // نقاط: (half, base) (0.5h, base) (ax, top) (0, top)
      final yy = u * u * u * base + 3 * u * u * t * base + 3 * u * t * t * top + t * t * t * top;
      final xx = u * u * u * half + 3 * u * u * t * bx + 3 * u * t * t * ax;
      final dy = (yy - y).abs();
      if (dy < bestDy) {
        bestDy = dy;
        best = xx;
      }
    }
    return best;
  }

  /// يبني الكنتور المفتوح (بلا الإغلاق السفلي) ليُختبر عدديًّا: يحيط بالتسمية تحت صف
  /// الأيقونات ولا يلمس أيقونات الجيران عند صف الأيقونات.
  static Path _contour(Size size, double half, double shoulder, double labelHalf, double labelShift) {
    final base = size.height - 1.5;
    final top = 4.0;
    final c = size.width / 2;
    final far = size.width * 8;
    // صف الأيقونات ينتهي عند y≈36 والتسمية تبدأ عند y≈42 (قيس بالاختبار). الكنتور يجب ألا
    // يتجاوز [shoulder] عند الأيقونات وألا يقل عن نصف التسمية تحتها؛ نبحث في شبكة صغيرة عن أنعم منحنى
    // يحقق الشرطين، وإلا نكتفي بحماية الأيقونات المجاورة.
    final iconBandBottom = 37.0 - labelShift / 2;
    final labelBandTop = 44.0 + labelShift / 2;
    var ax = half * 0.8;
    var bx = half * 0.5;
    var found = false;
    if (offsetAt(half, ax, bx, base, top, iconBandBottom) > shoulder) {
      double bestScore = -1;
      for (var a = half * 0.8; a >= half * 0.15; a -= half * 0.025) {
        for (var b = half * 0.5; b <= half * 0.98; b += half * 0.04) {
          final xi = offsetAt(half, a, b, base, top, iconBandBottom);
          if (xi > shoulder) continue;
          final xl = offsetAt(half, a, b, base, top, labelBandTop);
          if (xl < labelHalf + 4) continue;
          final score = a; // أوسع قمة ممكنة = أنعم شكل
          if (score > bestScore) {
            bestScore = score;
            ax = a;
            bx = b;
            found = true;
          }
        }
      }
      if (!found) {
        ax = half * 0.8;
        while (ax > half * 0.2 && offsetAt(half, ax, bx, base, top, iconBandBottom) > shoulder) {
          ax -= half * 0.02;
        }
      }
    }

    // تسمية أعرض مما يسمح به كتف الأيقونات: لا يوجد منحنى جرسي بسيط يحققهما معًا (قيس عدديًا)،
    // فنرسم كنتورًا بخصر: ضيق عند صف الأيقونات ثم ينفرج حول التسمية. الوضع العادي لا يمر من هنا.
    final waisted = shoulder.isFinite && labelHalf + 6 > shoulder;
    final Path contour;
    if (waisted) {
      final sh = shoulder - 4; // نصف عرض الخصر
      final lw = (labelHalf + 12).clamp(sh + 8, half); // نصف عرض الكنتور حول التسمية
      final yTop = 36.0; // نهاية صف الأيقونات
      final yLab = 52.0 + labelShift / 2;
      contour = Path()
        ..moveTo(-far, base)
        ..lineTo(c - half, base)
        ..cubicTo(c - (lw + half) / 2, base, c - lw, base - 8, c - lw, yLab)
        ..cubicTo(c - lw, (yTop + yLab) / 2, c - sh, (yTop + yLab) / 2, c - sh, yTop)
        ..cubicTo(c - sh, 16, c - sh * 0.6, top, c, top)
        ..cubicTo(c + sh * 0.6, top, c + sh, 16, c + sh, yTop)
        ..cubicTo(c + sh, (yTop + yLab) / 2, c + lw, (yTop + yLab) / 2, c + lw, yLab)
        ..cubicTo(c + lw, base - 8, c + (lw + half) / 2, base, c + half, base)
        ..lineTo(far, base);
    } else {
      contour = Path()
        ..moveTo(-far, base)
        ..lineTo(c - half, base)
        ..cubicTo(c - bx, base, c - ax, top, c, top)
        ..cubicTo(c + ax, top, c + bx, base, c + half, base)
        ..lineTo(far, base);
    }

    return contour;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 1.5;
    final top = 4.0;
    final c = size.width / 2;
    final far = size.width * 8;
    final contour = _contour(size, half, shoulder, labelHalf, labelShift);
    final fill = Path.from(contour)
      ..lineTo(far, size.height)
      ..lineTo(-far, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 0.9),
          radius: 0.9,
          colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(c - half, top, half * 2, base - top)),
    );

    canvas.drawPath(
      contour,
      Paint()
        ..color = color.withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      contour,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BumpPainter old) =>
      old.color != color || old.half != half || old.shoulder != shoulder || old.labelHalf != labelHalf || old.labelShift != labelShift;
}
