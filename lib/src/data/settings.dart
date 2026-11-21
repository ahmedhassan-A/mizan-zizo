import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/format/numfmt.dart';

/// إعدادات الجهاز المحلية: المظهر وشكل الأرقام (19.1: للضيف محليًا على الجهاز فقط).
enum MizanThemeMode { dark, light, system }

class SettingsState {
  const SettingsState({
    this.themeMode = MizanThemeMode.dark,
    this.numerals = MizanNumerals.latn,
  });

  final MizanThemeMode themeMode;
  final MizanNumerals numerals;

  SettingsState copyWith({MizanThemeMode? themeMode, MizanNumerals? numerals}) =>
      SettingsState(themeMode: themeMode ?? this.themeMode, numerals: numerals ?? this.numerals);
}

class SettingsController extends Notifier<SettingsState> {
  static const _kTheme = 'settings.theme';
  static const _kNumerals = 'settings.numerals';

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
    );
  }

  Future<void> setThemeMode(MizanThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTheme, mode.name);
  }

  Future<void> setNumerals(MizanNumerals numerals) async {
    state = state.copyWith(numerals: numerals);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kNumerals, numerals.name);
  }
}

final settingsProvider = NotifierProvider<SettingsController, SettingsState>(SettingsController.new);

final formatProvider = Provider<MizanFormat>((ref) => MizanFormat(ref.watch(settingsProvider).numerals));
