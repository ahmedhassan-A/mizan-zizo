import 'package:material_ui/material_ui.dart';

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
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  /// شارة عدد غير المقروء على تبويب التنبيهات.
  final int unreadAlerts;

  /// هامش طرفي: القوس المحيط بالأيقونة النشطة يبقى كاملًا حتى في التبويب الأول والأخير (لا قص عند زوايا الكبسولة).
  static const double maxEndInset = 34;

  /// أصغر عرض لمنطقة اللمس (48).
  static const double minTap = 48;

  static const tabs = [
    (icon: Icons.home_outlined, activeIcon: Icons.home, label: 'الرئيسية'),
    (icon: Icons.show_chart, activeIcon: Icons.show_chart, label: 'الأسعار'),
    (
      icon: Icons.account_balance_wallet_outlined,
      activeIcon: Icons.account_balance_wallet,
      label: 'المحفظة',
    ),
    (
      icon: Icons.notifications_outlined,
      activeIcon: Icons.notifications,
      label: 'التنبيهات',
    ),
    (icon: Icons.more_horiz, activeIcon: Icons.more_horiz, label: 'المزيد'),
  ];

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    // الخط الكبير يزيد ارتفاع الشريط بقدر زيادة التسمية فيبقى القوس والأيقونة والتسمية متناسبة.
    final barH =
        64 +
        (MediaQuery.textScalerOf(context).scale(12) * 1.2 - 14.4).clamp(
          0.0,
          double.infinity,
        );
    return SafeArea(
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
            color: const Color(0xFF12151A), // داكن في الثيمين (3.2)
            borderRadius: BorderRadius.circular(MizanRadii.pill),
            boxShadow: const [
              BoxShadow(
                color: Color(0x66000000),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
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
                            color: MizanPalette.dark.navGold,
                            half: h,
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
                              badgeCount: i == 3 ? unreadAlerts : 0,
                              reduceMotion: reduceMotion,
                              compact: compact,
                              barH: barH,
                              tabWidth: tabWidth,
                              labelMaxWidth: activeLabelW,
                              onTap: () => onTap(i),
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
    );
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
    required this.barH,
    required this.onTap,
  });

  final bool reduceMotion;
  final bool compact;
  final double barH;
  final double tabWidth;
  final double labelMaxWidth;
  final IconData icon;
  final String label;
  final bool active;
  final int badgeCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const navGold = MizanPalette.dark;
    final color = active ? navGold.navGold : navGold.muted;
    return Semantics(
      selected: active,
      button: true,
      label: label,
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
                      start: -6,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0CE7A),
                          shape: BoxShape.circle,
                          // حلقة داكنة تفصل الشارة عن الجرس الذهبي خلفها.
                          border: Border.all(color: const Color(0xFF101318), width: 1.5),
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 16,
                          minHeight: 16,
                        ),
                        child: Text(
                          '$badgeCount',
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
              const SizedBox(height: 2),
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
  _BumpPainter({required this.color, required this.half});

  final Color color;
  final double half;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 1.5;
    final top = 4.0;
    final c = size.width / 2;
    final far = size.width * 8;

    final contour = Path()
      ..moveTo(-far, base)
      ..lineTo(c - half, base)
      ..cubicTo(c - half * 0.5, base, c - half * 0.8, top, c, top)
      ..cubicTo(c + half * 0.8, top, c + half * 0.5, base, c + half, base)
      ..lineTo(far, base);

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
      old.color != color || old.half != half;
}
