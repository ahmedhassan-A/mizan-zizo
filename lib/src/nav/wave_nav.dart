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

  static const tabs = [
    (icon: Icons.home_outlined, activeIcon: Icons.home, label: 'الرئيسية'),
    (icon: Icons.show_chart, activeIcon: Icons.show_chart, label: 'الأسعار'),
    (icon: Icons.account_balance_wallet_outlined, activeIcon: Icons.account_balance_wallet, label: 'المحفظة'),
    (icon: Icons.notifications_outlined, activeIcon: Icons.notifications, label: 'التنبيهات'),
    (icon: Icons.more_horiz, activeIcon: Icons.more_horiz, label: 'المزيد'),
  ];

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
            MizanSpacing.x4, 0, MizanSpacing.x4, MizanSpacing.x2),
        child: Container(
          height: 74,
          decoration: BoxDecoration(
            color: const Color(0xFF12151A), // داكن في الثيمين (3.2)
            borderRadius: BorderRadius.circular(MizanRadii.pill),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6)),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final tabWidth = constraints.maxWidth / tabs.length;
              return Stack(
                children: [
                  // التلّة الذهبية المنزلقة تحت التبويب النشط.
                  AnimatedPositioned(
                    duration: reduceMotion ? Duration.zero : MizanMotion.base,
                    curve: MizanMotion.ease,
                    right: tabWidth * currentIndex, // RTL: الأول يمينًا
                    bottom: 0,
                    width: tabWidth,
                    height: 74,
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _BumpPainter(color: MizanPalette.dark.navGold),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        Expanded(
                          child: _WaveTab(
                            icon: i == currentIndex ? tabs[i].activeIcon : tabs[i].icon,
                            label: tabs[i].label,
                            active: i == currentIndex,
                            badgeCount: i == 3 ? unreadAlerts : 0,
                            reduceMotion: reduceMotion,
                            onTap: () => onTap(i),
                          ),
                        ),
                    ],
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
    required this.onTap,
  });

  final bool reduceMotion;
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
          height: 74,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              const SizedBox(height: 10),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedSlide(
                    offset: active ? const Offset(0, -0.14) : Offset.zero, // الأيقونة النشطة ترتفع داخل القوس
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
                      top: -4,
                      start: -8,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: const BoxDecoration(
                          color: Color(0xFFF0CE7A),
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '$badgeCount',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Color(0xFF17140E), fontSize: 10, height: 1),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(color: color, fontSize: 12, height: 1.2)),
            ],
          ),
        ),
      ),
    );
  }
}

/// يرسم الكنتور: خط ذهبي رفيع على الحافة السفلية يرتفع في قوس جرسي (~14px) تحت التبويب النشط
/// بتوهج ناعم وتعبئة خافتة، ويمتد الخط على عرض الشريط كله لأن الرسم يتجاوز حدود التبويب (مرجع Ahmed:
/// الشريط الأسود بكنتور متحرك حول الأيقونة النشطة؛ اللون ذهب ميزان لا الأحمر).
class _BumpPainter extends CustomPainter {
  _BumpPainter({required this.color});

  final Color color;

  static const double bumpHeight = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.height - 1.5;
    final c = size.width / 2;
    final half = size.width * 0.46; // الكتف يمتد حتى حافتي التبويب
    final top = base - bumpHeight;

    final contour = Path()
      ..moveTo(-size.width * 8, base)
      ..lineTo(c - half, base)
      ..cubicTo(c - half * 0.45, base, c - half * 0.5, top, c, top)
      ..cubicTo(c + half * 0.5, top, c + half * 0.45, base, c + half, base)
      ..lineTo(size.width * 8, base);

    final fill = Path.from(contour)
      ..lineTo(size.width * 8, size.height)
      ..lineTo(-size.width * 8, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.16), color.withValues(alpha: 0.0)],
        ).createShader(Rect.fromLTWH(0, top, size.width, bumpHeight + 2)),
    );

    canvas.drawPath(
      contour,
      Paint()
        ..color = color.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawPath(
      contour,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BumpPainter old) => old.color != color;
}
