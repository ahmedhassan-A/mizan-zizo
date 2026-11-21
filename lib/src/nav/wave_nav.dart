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
          height: 64,
          decoration: BoxDecoration(
            color: const Color(0xFF12151A), // داكن في الثيمين (3.2)
            borderRadius: BorderRadius.circular(MizanRadii.pill),
            boxShadow: const [
              BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 6)),
            ],
          ),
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
                    height: 64,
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
    required this.onTap,
  });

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
          height: 64,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedScale(
                    scale: active ? 1.1 : 1.0, // النشط يكبر ~10% (6.8)
                    duration: MizanMotion.fast,
                    curve: MizanMotion.ease,
                    child: Icon(icon, color: color, size: 24),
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

/// يرسم التلّة: خط ذهبي رفيع على الحافة السفلية يرتفع في قوس ناعم (~5px)
/// مملوء بذهبي باهت تحت موضع التبويب النشط (3.2).
class _BumpPainter extends CustomPainter {
  _BumpPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final bumpHeight = 5.0;
    final center = size.width / 2;
    final halfBump = size.width * 0.38;

    final fill = Path()
      ..moveTo(0, size.height)
      ..lineTo(center - halfBump, size.height)
      ..cubicTo(
        center - halfBump * 0.6, size.height,
        center - halfBump * 0.55, size.height - bumpHeight,
        center, size.height - bumpHeight,
      )
      ..cubicTo(
        center + halfBump * 0.55, size.height - bumpHeight,
        center + halfBump * 0.6, size.height,
        center + halfBump, size.height,
      )
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.18));

    final stroke = Path()
      ..moveTo(0, size.height - 1)
      ..lineTo(center - halfBump, size.height - 1)
      ..cubicTo(
        center - halfBump * 0.6, size.height - 1,
        center - halfBump * 0.55, size.height - bumpHeight - 1,
        center, size.height - bumpHeight - 1,
      )
      ..cubicTo(
        center + halfBump * 0.55, size.height - bumpHeight - 1,
        center + halfBump * 0.6, size.height - 1,
        center + halfBump, size.height - 1,
      )
      ..lineTo(size.width, size.height - 1);

    canvas.drawPath(
        stroke,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_BumpPainter old) => old.color != color;
}
