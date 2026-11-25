// ignore_for_file: depend_on_referenced_packages
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'support/fake_rewarded_gateway.dart';

class _ThrowingStore extends InMemorySharedPreferencesStore {
  _ThrowingStore() : super.empty();
  static int attempts = 0;
  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    attempts++;
    throw StateError('disk full');
  }
}

class _Gw implements AuthGateway {
  final _c = StreamController<AuthIdentity?>.broadcast();
  AuthIdentity? _cur;
  @override
  AuthIdentity? get current => _cur;
  @override
  Stream<AuthIdentity?> get changes => _c.stream;
  void as(String? id) {
    _cur = id == null ? null : AuthIdentity(userId: id);
    _c.add(_cur);
  }

  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) => throw UnimplementedError();
  @override
  Future<SignUpOutcome> signUp(String e, String p) =>
      throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendPasswordReset(String e) async {}
  @override
  Future<AuthIdentity> updatePassword(String p) => throw UnimplementedError();
}

void main() {
  final t0 = DateTime(2026, 11, 25, 12, 0);
  setUp(() {
    mizanClock = () => t0;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(() => mizanClock = DateTime.now);

  Future<ProviderContainer> boot(
    _Gw gw,
    RewardedAdGateway g, {
    bool watch = true,
  }) async {
    final c = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(gw),
        rewardedAdGatewayProvider.overrideWithValue(g),
      ],
    );
    addTearDown(c.dispose);
    c.read(authProvider);
    if (watch) {
      c.listen(compareUnlockEndsAtProvider, (_, _) {});
    } else {
      c.read(compareUnlockEndsAtProvider);
    }
    c.read(freshnessClockProvider.notifier).touch();
    await Future<void>.delayed(Duration.zero);
    return c;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  test('grant survives a restart for the same account', () async {
    final gw = _Gw()..as('A');
    var c = await boot(gw, outcomeGateway(RewardedAdOutcome.earned));
    await c.read(rewardedCompareRequesterProvider).request();
    await settle();
    expect(c.read(compareUnlockProvider), isTrue);
    c.dispose();
    mizanClock = () => t0.add(const Duration(hours: 3));
    c = await boot(gw, outcomeGateway(RewardedAdOutcome.dismissed));
    await settle();
    c.read(freshnessClockProvider.notifier).touch();
    expect(c.read(compareUnlockProvider), isTrue);
    expect(
      c.read(compareUnlockEndsAtProvider),
      t0.add(const Duration(hours: 12)),
    );
  });

  test('grant after 12h is gone after a restart', () async {
    final gw = _Gw()..as('A');
    var c = await boot(gw, outcomeGateway(RewardedAdOutcome.earned));
    await c.read(rewardedCompareRequesterProvider).request();
    await settle();
    c.dispose();
    mizanClock = () => t0.add(const Duration(hours: 12));
    c = await boot(gw, outcomeGateway(RewardedAdOutcome.dismissed));
    await settle();
    expect(c.read(compareUnlockEndsAtProvider), isNull);
  });

  test(
    'A to B in the same process and after a restart: B never gets As grant',
    () async {
      final gw = _Gw()..as('A');
      var c = await boot(gw, outcomeGateway(RewardedAdOutcome.earned));
      await c.read(rewardedCompareRequesterProvider).request();
      await settle();
      expect(c.read(compareUnlockProvider), isTrue);
      gw.as('B');
      await settle();
      expect(c.read(compareUnlockEndsAtProvider), isNull);
      expect(c.read(compareUnlockProvider), isFalse);
      gw.as('A');
      await settle();
      expect(
        c.read(compareUnlockProvider),
        isTrue,
        reason: 'As own grant returns to A',
      );
      c.dispose();
      final gw2 = _Gw()..as('B');
      c = await boot(gw2, outcomeGateway(RewardedAdOutcome.dismissed));
      await settle();
      expect(c.read(compareUnlockEndsAtProvider), isNull);
    },
  );

  test(
    'guest grant does not carry to a signed-in user and vice versa',
    () async {
      final gw = _Gw();
      final c = await boot(gw, outcomeGateway(RewardedAdOutcome.earned));
      await c.read(rewardedCompareRequesterProvider).request();
      await settle();
      expect(c.read(compareUnlockProvider), isTrue);
      gw.as('A');
      await settle();
      expect(c.read(compareUnlockProvider), isFalse);
    },
  );

  test(
    'account changes while the ad is showing: earned is not credited to anyone',
    () async {
      final gw = _Gw()..as('A');
      final hold = Completer<RewardedAdOutcome>();
      final c = await boot(gw, FakeRewardedGateway(() => hold.future));
      final f = c.read(rewardedCompareRequesterProvider).request();
      await settle();
      gw.as('B');
      await settle();
      hold.complete(RewardedAdOutcome.earned);
      expect(await f, RewardedAdOutcome.accountChanged);
      expect(c.read(compareUnlockProvider), isFalse);
      gw.as('A');
      await settle();
      expect(
        c.read(compareUnlockProvider),
        isTrue,
        reason: 'a genuine earned event is kept for the ORIGINAL account A',
      );
    },
  );

  test('account changes during the ad with NO listener on the unlock provider: still not credited', () async {
    final gw = _Gw()..as('A');
    final hold = Completer<RewardedAdOutcome>();
    final c = await boot(
      gw,
      FakeRewardedGateway(() => hold.future),
      watch: false,
    );
    final f = c.read(rewardedCompareRequesterProvider).request();
    await settle();
    gw.as('B');
    await settle();
    hold.complete(RewardedAdOutcome.earned);
    expect(await f, RewardedAdOutcome.accountChanged);
    expect(c.read(compareUnlockEndsAtProvider), isNull);
  });

  test('persisted record far in the future (clock set back) is capped at 12h from now', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      CompareUnlockEndsAt.prefsKey:
          '{"guest":${t0.add(const Duration(days: 30)).millisecondsSinceEpoch}}',
    });
    final c = await boot(_Gw(), outcomeGateway(RewardedAdOutcome.dismissed));
    await settle();
    expect(
      c.read(compareUnlockEndsAtProvider),
      t0.add(const Duration(hours: 12)),
    );
  });

  test('corrupt or foreign records are ignored (locked)', () async {
    for (final raw in [
      '',
      'garbage',
      '{"guest":"notanumber"}',
      '[1,2]',
      '{"user:Z":${t0.add(const Duration(hours: 1)).millisecondsSinceEpoch}}',
    ]) {
      SharedPreferences.setMockInitialValues(<String, Object>{
        CompareUnlockEndsAt.prefsKey: raw,
      });
      final c = await boot(_Gw(), outcomeGateway(RewardedAdOutcome.dismissed));
      await settle();
      expect(c.read(compareUnlockEndsAtProvider), isNull, reason: raw);
    }
  });

  test(
    'B earning keeps As granted 12h (per-scope map, both survive a restart)',
    () async {
      final gw = _Gw()..as('A');
      var c = await boot(gw, outcomeGateway(RewardedAdOutcome.earned));
      await c.read(rewardedCompareRequesterProvider).request();
      await settle();
      final aEnds = c.read(compareUnlockEndsAtProvider)!;
      gw.as('B');
      await settle();
      expect(c.read(compareUnlockProvider), isFalse);
      mizanClock = () => t0.add(const Duration(hours: 1));
      c.read(freshnessClockProvider.notifier).touch();
      await c.read(rewardedCompareRequesterProvider).request();
      await settle();
      expect(c.read(compareUnlockProvider), isTrue);
      c.dispose();
      // restart as A: A's original end time is intact
      final c2 = await boot(
        _Gw()..as('A'),
        outcomeGateway(RewardedAdOutcome.dismissed),
      );
      await settle();
      expect(c2.read(compareUnlockEndsAtProvider), aEnds);
      // restart as B: B has its own
      final c3 = await boot(
        _Gw()..as('B'),
        outcomeGateway(RewardedAdOutcome.dismissed),
      );
      await settle();
      expect(
        c3.read(compareUnlockEndsAtProvider),
        t0.add(const Duration(hours: 13)),
      );
    },
  );

  test('old async load vs a new grant: the new grant wins', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      CompareUnlockEndsAt.prefsKey:
          '{"guest":${t0.add(const Duration(hours: 2)).millisecondsSinceEpoch}}',
    });
    final c = ProviderContainer(
      overrides: [
        rewardedAdGatewayProvider.overrideWithValue(
          outcomeGateway(RewardedAdOutcome.earned),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.listen(compareUnlockEndsAtProvider, (_, _) {});
    c.read(freshnessClockProvider.notifier).touch();
    // grant synchronously before the async load resolves
    c
        .read(compareUnlockEndsAtProvider.notifier)
        .grantUntil(t0.add(const Duration(hours: 12)));
    await settle();
    expect(
      c.read(compareUnlockEndsAtProvider),
      t0.add(const Duration(hours: 12)),
    );
  });

  test(
    'persist-write failure: grant stays in memory (and across A-B-A), no crash',
    () async {
      final gw = _Gw()..as('A');
      final c = await boot(gw, outcomeGateway(RewardedAdOutcome.earned));
      SharedPreferences.resetStatic();
      SharedPreferencesStorePlatform.instance = _ThrowingStore();
      c
          .read(compareUnlockEndsAtProvider.notifier)
          .grantUntil(t0.add(const Duration(hours: 12)));
      await settle();
      expect(
        _ThrowingStore.attempts,
        greaterThan(0),
        reason: 'the write was really attempted and failed',
      );
      expect(c.read(compareUnlockProvider), isTrue);
      gw.as('B');
      await settle();
      expect(c.read(compareUnlockProvider), isFalse);
      gw.as('A');
      await settle();
      expect(
        c.read(compareUnlockProvider),
        isTrue,
        reason: 'in-memory copy survives scope flip',
      );
    },
  );

  test('scope changes while the old scope load is pending: load does not leak into the new scope', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      CompareUnlockEndsAt.prefsKey:
          '{"guest":${t0.add(const Duration(hours: 2)).millisecondsSinceEpoch}}',
    });
    final gw = _Gw();
    final c = await boot(gw, outcomeGateway(RewardedAdOutcome.dismissed));
    gw.as('B'); // before the guest load had a chance to apply
    await settle();
    expect(c.read(compareUnlockProvider), isFalse);
    gw.as(null);
    await settle();
    expect(
      c.read(compareUnlockProvider),
      isTrue,
      reason: 'guest grant returns to guest only',
    );
  });

  test('startup: guest request finishing after auth resolves to a user credits nobody', () async {
    final gw = _Gw();
    final hold = Completer<RewardedAdOutcome>();
    final c = await boot(gw, FakeRewardedGateway(() => hold.future));
    final f = c.read(rewardedCompareRequesterProvider).request();
    await settle();
    gw.as('A');
    await settle();
    hold.complete(RewardedAdOutcome.earned);
    expect(await f, RewardedAdOutcome.accountChanged);
    expect(c.read(compareUnlockProvider), isFalse, reason: 'not the new user');
    gw.as(null);
    await settle();
    expect(
      c.read(compareUnlockProvider),
      isTrue,
      reason: 'kept for the guest scope that watched',
    );
  });

  test('earned callback after the show cap: honored once for the ORIGINAL scope, never the new account', () async {
    final gw = _Gw()..as('A');
    final hold = Completer<RewardedAdOutcome>();
    final c = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(gw),
        rewardedAdGatewayProvider.overrideWithValue(
          FakeRewardedGateway(() => hold.future),
        ),
        rewardedAdShowCapProvider.overrideWithValue(
          const Duration(milliseconds: 50),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.read(authProvider);
    c.listen(compareUnlockEndsAtProvider, (_, _) {});
    c.read(freshnessClockProvider.notifier).touch();
    await settle();
    expect(
      await c.read(rewardedCompareRequesterProvider).request(),
      RewardedAdOutcome.failed,
    );
    gw.as('B');
    await settle();
    hold.complete(RewardedAdOutcome.earned); // late, genuine earned event
    await settle();
    expect(c.read(compareUnlockProvider), isFalse, reason: 'B must not get it');
    gw.as('A');
    await settle();
    expect(
      c.read(compareUnlockProvider),
      isTrue,
      reason: 'A keeps the late reward',
    );
    final stored = (await SharedPreferences.getInstance()).getString(
      CompareUnlockEndsAt.prefsKey,
    )!;
    expect(stored, contains('"user:A"'));
    expect(stored, isNot(contains('"user:B"')));
  });

  test('late dismissed/failed after the cap credits nobody', () async {
    final hold = Completer<RewardedAdOutcome>();
    final c = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(_Gw()..as('A')),
        rewardedAdGatewayProvider.overrideWithValue(
          FakeRewardedGateway(() => hold.future),
        ),
        rewardedAdShowCapProvider.overrideWithValue(
          const Duration(milliseconds: 50),
        ),
      ],
    );
    addTearDown(c.dispose);
    c.read(authProvider);
    c.listen(compareUnlockEndsAtProvider, (_, _) {});
    c.read(freshnessClockProvider.notifier).touch();
    await settle();
    await c.read(rewardedCompareRequesterProvider).request();
    hold.complete(RewardedAdOutcome.dismissed);
    await settle();
    expect(c.read(compareUnlockProvider), isFalse);
  });

  test('CHANGED SCOPE: earned callback after dismissed credits ONLY the original account A, never the active B', () async {
    final gw = _Gw()..as('A');
    final g = FakeRewardedGateway(() async => RewardedAdOutcome.dismissed);
    final c = await boot(gw, g);
    expect(
      await c.read(rewardedCompareRequesterProvider).request(),
      RewardedAdOutcome.dismissed,
    );
    gw.as('B');
    await settle();
    g.onEarned!(); // SDK earned event arrives while B is signed in
    await settle();
    expect(
      c.read(compareUnlockProvider),
      isFalse,
      reason: 'B must stay locked',
    );
    final stored = (await SharedPreferences.getInstance()).getString(
      CompareUnlockEndsAt.prefsKey,
    )!;
    expect(stored, contains('"user:A"'));
    expect(stored, isNot(contains('"user:B"')));
    gw.as('A');
    await settle();
    expect(c.read(compareUnlockProvider), isTrue, reason: 'A gets it back');
  });
}
