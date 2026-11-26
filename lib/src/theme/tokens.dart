import 'package:material_ui/material_ui.dart';

/// رموز التصميم المعتمدة — الفصل 5.3 من وثيقة الهدف.
/// القاعدة: لا قيمة لون خارج الرموز أبدًا.
class MizanPalette {
  const MizanPalette._({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.hairline,
    required this.text,
    required this.muted,
    required this.faint,
    required this.gold,
    required this.goldBright,
    required this.goldDeep,
    required this.silver,
    required this.up,
    required this.down,
    required this.warn,
    required this.info,
    required this.navGold,
    required this.onGold,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color hairline;
  final Color text;
  final Color muted;
  final Color faint;
  final Color gold;
  final Color goldBright;
  final Color goldDeep;
  final Color silver;
  final Color up;
  final Color down;
  final Color warn;
  final Color info;
  final Color navGold;

  /// لون النص/الأيقونة فوق خلفية الذهب (أزرار ممتلئة): داكن في الغامق، أبيض في الفاتح لأن الذهب الفاتح أُغمق للتباين.
  final Color onGold;

  /// الثيم الغامق (الافتراضي) — الفصل 5.3.
  static const dark = MizanPalette._(
    bg: Color(0xFF000000),
    // سطوح مرفوعة عن الأسود الصافي كمرجع Ember (بطاقات #191919 تقريبًا في المرجع)؛ الشعرية تبقى 8%.
    surface: Color(0xFF19191B),
    surface2: Color(0xFF232326),
    hairline: Color(0x14FFFFFF), // أبيض 8%
    text: Color(0xFFF2F2F2),
    muted: Color(0xFF9B9B9E),
    faint: Color(0xFF8A8A8D),
    gold: Color(0xFFD9B25E),
    goldBright: Color(0xFFF0CE7A),
    goldDeep: Color(0xFF8F6F2A),
    silver: Color(0xFFB9C2CC),
    up: Color(0xFF3DDC97),
    down: Color(0xFFFF6B6B),
    warn: Color(0xFFF5A524),
    info: Color(0xFF6EA8FF),
    navGold: Color(0xFFF0CE7A),
    onGold: Color(0xFF17140E),
  );

  /// الثيم الفاتح — الفصل 5.3.
  static const light = MizanPalette._(
    bg: Color(0xFFF7F4EC),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFF1EDE2),
    hairline: Color(0x1A2B2416), // أسود دافئ 10%
    text: Color(0xFF17140E),
    muted: Color(0xFF6F6A5C),
    faint: Color(0xFF6D6A61),
    gold: Color(0xFF896419),
    goldBright: Color(0xFFC9981F),
    goldDeep: Color(0xFF6F5112),
    silver: Color(0xFF616B76),
    up: Color(0xFF0F7950),
    down: Color(0xFFC03939),
    warn: Color(0xFF906006),
    info: Color(0xFF2C65D2),
    navGold: Color(0xFFF0CE7A),
    onGold: Color(0xFFFFFFFF),
  );
}

/// الزوايا — الفصل 5.6.
class MizanRadii {
  static const double sm = 12;
  static const double md = 18;
  static const double lg = 26;
  static const double pill = 999;
}

/// نظام مسافات على أساس 4px — الفصل 5.6.
class MizanSpacing {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
}

/// رموز الحركة المسماة — الفصل 5.7. تُستخدم بالاسم لا بقيم مبعثرة.
class MizanMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration base = Duration(milliseconds: 250);
  static const Duration slow = Duration(milliseconds: 400);
  static const Duration priceFlash = Duration(milliseconds: 600);
  static const Duration chartDraw = Duration(milliseconds: 700);
  static const Duration stagger = Duration(milliseconds: 40);
  static const Cubic ease = Cubic(0.2, 0.8, 0.2, 1);
}

/// مقياس الأحجام (بكسل/ارتفاع سطر) — الفصل 5.5.
class MizanType {
  static const double s12 = 12, h12 = 16;
  static const double s14 = 14, h14 = 20;
  static const double s16 = 16, h16 = 24;
  static const double s20 = 20, h20 = 28;
  static const double s28 = 28, h28 = 34;
  static const double hero = 40, heroH = 44;
  static const double heroPrice = 46; // حجم السعر الرئيسي على الموبايل
}
