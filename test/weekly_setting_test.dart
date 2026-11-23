import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('weekly summary is off by default and the choice persists', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final c = ProviderContainer();
    addTearDown(c.dispose);
    expect(c.read(settingsProvider).weeklySummary, isFalse);
    await c.read(settingsProvider.notifier).setWeeklySummary(true);
    expect(c.read(settingsProvider).weeklySummary, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('settings.weeklySummary'), isTrue);
    // جلسة جديدة تقرأ الاختيار المحفوظ.
    final c2 = ProviderContainer();
    addTearDown(c2.dispose);
    c2.read(settingsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(c2.read(settingsProvider).weeklySummary, isTrue);
  });
}
