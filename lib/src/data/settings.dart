import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/assets/catalog.dart';
import '../core/format/numfmt.dart';

/// الأصول اللي بتظهر في بطاقة الرئيسية افتراضيًّا (قبل ما المستخدم يختار).
const kDefaultHomeAssets = <String>['GOLD_24', 'GOLD_18', 'GOLD_POUND', 'SILVER_999', 'USD'];

/// إعدادات الجهاز المحلية: المظهر وشكل الأرقام (19.1: للضيف محليًا على الجهاز فقط).
enum MizanThemeMode { dark, light, system }

/// لغة الواجهة: العربية افتراضيًّا (RTL)، أو الإنجليزية (LTR)، أو تتبع النظام (عربي/إنجليزي فقط).
enum MizanLanguage { ar, en, system }

class SettingsState {
  const SettingsState({
    this.themeMode = MizanThemeMode.dark,
    this.numerals = MizanNumerals.latn,
    this.language = MizanLanguage.ar,
    this.hideAmounts = false,
    this.weeklySummary = false,
    this.homeAssets = kDefaultHomeAssets,
  });

  final MizanThemeMode themeMode;
  final MizanNumerals numerals;
  final MizanLanguage language;

  /// إخفاء الأرقام الحساسة (19.5): وضع «إخفاء سريع» مستقل يستبدل المبالغ بنقاط.
  final bool hideAmounts;

  /// بطاقة الملخص الأسبوعي داخل التطبيق (19.6): معطلة افتراضيًّا، وتفعيلها اختيار المستخدم.
  final bool weeklySummary;

  /// العيارات/المعادن/العملات المفضلة اللي تظهر في بطاقة الرئيسية (7.8 بند 5). اختيار عرض فقط: مفيش تحويل عملة.
  final List<String> homeAssets;

  SettingsState copyWith(
          {MizanThemeMode? themeMode,
          MizanNumerals? numerals,
          MizanLanguage? language,
          bool? hideAmounts,
          bool? weeklySummary,
          List<String>? homeAssets}) =>
      SettingsState(
        themeMode: themeMode ?? this.themeMode,
        numerals: numerals ?? this.numerals,
        language: language ?? this.language,
        hideAmounts: hideAmounts ?? this.hideAmounts,
        weeklySummary: weeklySummary ?? this.weeklySummary,
        homeAssets: homeAssets ?? this.homeAssets,
      );
}

class SettingsController extends Notifier<SettingsState> {
  static const _kTheme = 'settings.theme';
  static const _kNumerals = 'settings.numerals';
  static const _kLanguage = 'settings.language';
  static const _kHideAmounts = 'settings.hideAmounts';
  static const _kWeekly = 'settings.weeklySummary';
  static const _kHomeAssets = 'settings.homeAssets';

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
      language: MizanLanguage.values.asNameMap()[prefs.getString(_kLanguage)] ?? MizanLanguage.ar,
      hideAmounts: prefs.getBool(_kHideAmounts) ?? false,
      weeklySummary: prefs.getBool(_kWeekly) ?? false,
      homeAssets: _validHome(prefs.getStringList(_kHomeAssets)),
    );
  }

  /// يقبل بس رموز موجودة في الكتالوج؛ غير كده (أو غياب القيمة) يرجع للافتراضي.
  static List<String> _validHome(List<String>? raw) {
    if (raw == null) return kDefaultHomeAssets;
    final known = {for (final a in kAssets) a.code};
    return [for (final c in raw) if (known.contains(c)) c];
  }

  Future<void> toggleHomeAsset(String code) async {
    final cur = {...state.homeAssets};
    cur.contains(code) ? cur.remove(code) : cur.add(code);
    // الترتيب ثابت حسب الكتالوج.
    final next = [for (final a in kAssets) if (cur.contains(a.code)) a.code];
    state = state.copyWith(homeAssets: next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kHomeAssets, next);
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

  Future<void> setLanguage(MizanLanguage language) async {
    state = state.copyWith(language: language);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLanguage, language.name);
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
