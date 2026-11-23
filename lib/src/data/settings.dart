import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/format/numfmt.dart';

/// إعدادات الجهاز المحلية: المظهر وشكل الأرقام (19.1: للضيف محليًا على الجهاز فقط).
enum MizanThemeMode { dark, light, system }

class SettingsState {
  const SettingsState({
    this.themeMode = MizanThemeMode.dark,
    this.numerals = MizanNumerals.latn,
    this.hideAmounts = false,
    this.weeklySummary = false,
  });

  final MizanThemeMode themeMode;
  final MizanNumerals numerals;

  /// إخفاء الأرقام الحساسة (19.5): وضع «إخفاء سريع» مستقل يستبدل المبالغ بنقاط.
  final bool hideAmounts;

  /// بطاقة الملخص الأسبوعي داخل التطبيق (19.6): معطلة افتراضيًّا، وتفعيلها اختيار المستخدم.
  final bool weeklySummary;

  SettingsState copyWith(
          {MizanThemeMode? themeMode, MizanNumerals? numerals, bool? hideAmounts, bool? weeklySummary}) =>
      SettingsState(
        themeMode: themeMode ?? this.themeMode,
        numerals: numerals ?? this.numerals,
        hideAmounts: hideAmounts ?? this.hideAmounts,
        weeklySummary: weeklySummary ?? this.weeklySummary,
      );
}

class SettingsController extends Notifier<SettingsState> {
  static const _kTheme = 'settings.theme';
  static const _kNumerals = 'settings.numerals';
  static const _kHideAmounts = 'settings.hideAmounts';
  static const _kWeekly = 'settings.weeklySummary';

  @override
  SettingsState build() {
    _restore();
    return const SettingsState();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString(_kTheme);
    final n = prefs.getString(_kNumerals);
    state = SettingsState(
      themeMode: MizanThemeMode.values.asNameMap()[t] ?? MizanThemeMode.dark,
      numerals: n == 'arab' ? MizanNumerals.arab : MizanNumerals.latn,
      hideAmounts: prefs.getBool(_kHideAmounts) ?? false,
      weeklySummary: prefs.getBool(_kWeekly) ?? false,
    );
  }

  Future<void> setThemeMode(MizanThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTheme, mode.name);
  }

  Future<void> setHideAmounts(bool hide) async {
    state = state.copyWith(hideAmounts: hide);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kHideAmounts, hide);
  }

  Future<void> setWeeklySummary(bool on) async {
    state = state.copyWith(weeklySummary: on);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kWeekly, on);
  }

  Future<void> setNumerals(MizanNumerals numerals) async {
    state = state.copyWith(numerals: numerals);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kNumerals, numerals.name);
  }
}

final settingsProvider = NotifierProvider<SettingsController, SettingsState>(SettingsController.new);

/// صيغة تُخفي كل الأرقام الحساسة (وضع «إخفاء سريع» 19.5).
class MaskedFormat extends MizanFormat {
  MaskedFormat(super.numerals);

  @override
  String number(Decimal value, {int? decimals, bool alwaysSign = false}) => '•••';
}

final formatProvider = Provider<MizanFormat>((ref) {
  final s = ref.watch(settingsProvider);
  return s.hideAmounts ? MaskedFormat(s.numerals) : MizanFormat(s.numerals);
});
