import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _boot(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final c = ProviderContainer();
  addTearDown(c.dispose);
  c.read(settingsProvider);
  await Future<void>.delayed(const Duration(milliseconds: 20));
  return c;
}

void main() {
  test('default favorites = the original home list', () async {
    final c = await _boot({});
    expect(c.read(settingsProvider).homeAssets, kDefaultHomeAssets);
  });

  test('toggle adds/removes, keeps catalog order and persists', () async {
    final c = await _boot({});
    final n = c.read(settingsProvider.notifier);
    await n.toggleHomeAsset('GOLD_21');
    await n.toggleHomeAsset('GOLD_24');
    expect(c.read(settingsProvider).homeAssets, ['GOLD_21', 'GOLD_18', 'GOLD_POUND', 'SILVER_999', 'USD']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('settings.homeAssets'), c.read(settingsProvider).homeAssets);
    final c2 = await _boot({'settings.homeAssets': ['EUR', 'GOLD_14']});
    expect(c2.read(settingsProvider).homeAssets, ['EUR', 'GOLD_14'], reason: 'restored as saved');
  });

  test('unknown saved codes are dropped; an empty choice stays empty (user choice)', () async {
    final c = await _boot({'settings.homeAssets': ['NOPE', 'USD']});
    expect(c.read(settingsProvider).homeAssets, ['USD']);
    final c2 = await _boot({'settings.homeAssets': <String>[]});
    expect(c2.read(settingsProvider).homeAssets, isEmpty);
  });
}
