// ignore_for_file: depend_on_referenced_packages
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/fake_rewarded_gateway.dart';

/// Store whose first read is held until [gate] completes: models a slow
/// disk read at launch while the persisted unlock is not yet loaded.
class _GatedStore extends InMemorySharedPreferencesStore {
  // ignore: use_super_parameters
  _GatedStore(Map<String, Object> data, this.gate) : super.withData(data);
  final Completer<void> gate;
  @override
  Future<Map<String, Object>> getAll() async {
    await gate.future;
    return super.getAll();
  }
}

void main() {
  final t0 = DateTime(2026, 11, 25, 12, 0);
  setUp(() => mizanClock = () => t0);
  tearDown(() => mizanClock = DateTime.now);

  test('ad tapped while the persisted unlock is still loading: no ad, no extension', () async {
    final endsMs = t0.add(const Duration(hours: 5)).millisecondsSinceEpoch;
    final gate = Completer<void>();
    SharedPreferences.resetStatic();
    SharedPreferencesStorePlatform.instance = _GatedStore({
      'flutter.${CompareUnlockEndsAt.prefsKey}': jsonEncode({'guest': endsMs}),
    }, gate);
    final g = outcomeGateway(RewardedAdOutcome.earned);
    final c = ProviderContainer(
      overrides: [rewardedAdGatewayProvider.overrideWithValue(g)],
    );
    addTearDown(c.dispose);
    c.listen(compareUnlockEndsAtProvider, (_, _) {});
    c.read(freshnessClockProvider.notifier).touch();
    await Future<void>.delayed(Duration.zero);
    final req = c.read(rewardedCompareRequesterProvider).request();
    Timer(const Duration(milliseconds: 30), gate.complete);
    final r = await req;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(g.shows, 0, reason: 'already unlocked on disk: no ad');
    expect(r, isNull);
    expect(
      c.read(compareUnlockEndsAtProvider),
      DateTime.fromMillisecondsSinceEpoch(endsMs),
    );
  });
}
