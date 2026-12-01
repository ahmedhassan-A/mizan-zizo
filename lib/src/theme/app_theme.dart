import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// ثيمات ميزان من رموز التصميم — الفصل 5.
/// الخط الوحيد IBM Plex Sans Arabic بأوزان 400/500/600 يُخدَم من أصول التطبيق (5.5).
class MizanTheme {
  // ThemeData مع خصائص WidgetStateProperty لا يتساوى مع نفسه إذا أُعيد بناؤه،
  // فيُشغّل AnimatedTheme انتقالًا عند كل إعادة بناء. نخزّنه مرة لكل (لوحة، سطوع).
  static final Map<(MizanPalette, Brightness), ThemeData> _cache = {};

  static ThemeData from(MizanPalette p, Brightness brightness) =>
      _cache.putIfAbsent((p, brightness), () => _build(p, brightness));

  static ThemeData _build(MizanPalette p, Brightness brightness) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'IBMPlexSansArabic',
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: p.gold,
        onPrimary: brightness == Brightness.dark ? const Color(0xFF17140E) : Colors.white,
        secondary: p.silver,
        onSecondary: p.bg,
        error: p.down,
        onError: Colors.white,
        surface: p.surface,
        onSurface: p.text,
      ),
    );
    return base.copyWith(
      inputDecorationTheme: const InputDecorationTheme(helperMaxLines: 4, errorMaxLines: 4),
      dividerTheme: DividerThemeData(color: p.hairline, thickness: 1, space: 1),
      cardTheme: CardThemeData(
        color: p.surface,
        elevation: 0, // بلا ظل؛ الرفع بدرجة السطح والخط الرفيع (5.6)
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MizanRadii.md),
          side: BorderSide(color: p.hairline),
        ),
      ),
      textTheme: base.textTheme
          .apply(fontFamily: 'IBMPlexSansArabic', bodyColor: p.text, displayColor: p.text)
          .copyWith(
            displayLarge: const TextStyle(
              fontFamily: 'IBMPlexSansArabic',
              fontSize: MizanType.heroPrice,
              height: 1,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
      switchTheme: brightness != Brightness.light ? null : SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? (brightness == Brightness.light ? const Color(0xFFFFFFFF) : p.onGold) : p.muted),
        trackColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? p.gold : p.surface2),
        trackOutlineColor: WidgetStateProperty.resolveWith((st) => st.contains(WidgetState.selected) ? p.gold : p.faint.withValues(alpha: 0.6)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.surface2,
        contentTextStyle: TextStyle(color: p.text, fontFamily: 'IBMPlexSansArabic'),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MizanRadii.sm)),
      ),
      splashFactory: NoSplash.splashFactory,
    );
  }

  static ThemeData dark() => from(MizanPalette.dark, Brightness.dark);
  static ThemeData light() => from(MizanPalette.light, Brightness.light);
}

/// وصول سريع للوحة الألوان الحالية.
extension MizanPaletteX on BuildContext {
  MizanPalette get palette =>
      Theme.of(this).brightness == Brightness.dark ? MizanPalette.dark : MizanPalette.light;
}
