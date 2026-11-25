import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

class _G implements RewardedAdGateway {
  _G(this.run);
  Future<RewardedAdOutcome> Function() run;
  @override
  Future<RewardedAdOutcome> showRewarded() => run();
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
    Duration? timeout,
    bool watch = true,
  }) async {
    final c = ProviderContainer(
      overrides: [
        authGatewayProvider.overrideWithValue(gw),
        rewardedAdGatewayProvider.overrideWithValue(g),
        if (timeout != null)
          rewardedAdTimeoutProvider.overrideWithValue(timeout),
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
    var c = await boot(gw, _G(() async => RewardedAdOutcome.earned));
    await c.read(rewardedCompareRequesterProvider).request();
    await settle();
    expect(c.read(compareUnlockProvider), isTrue);
    c.dispose();
    mizanClock = () => t0.add(const Duration(hours: 3));
    c = await boot(gw, _G(() async => RewardedAdOutcome.unavailable));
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
    var c = await boot(gw, _G(() async => RewardedAdOutcome.earned));
    await c.read(rewardedCompareRequesterProvider).request();
    await settle();
    c.dispose();
    mizanClock = () => t0.add(const Duration(hours: 12));
    c = await boot(gw, _G(() async => RewardedAdOutcome.unavailable));
    await settle();
    expect(c.read(compareUnlockEndsAtProvider), isNull);
  });

  test(
    'A to B in the same process and after a restart: B never gets As grant',
    () async {
      final gw = _Gw()..as('A');
      var c = await boot(gw, _G(() async => RewardedAdOutcome.earned));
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
      c = await boot(gw2, _G(() async => RewardedAdOutcome.unavailable));
      await settle();
      expect(c.read(compareUnlockEndsAtProvider), isNull);
    },
  );

  test(
    'guest grant does not carry to a signed-in user and vice versa',
    () async {
      final gw = _Gw();
      final c = await boot(gw, _G(() async => RewardedAdOutcome.earned));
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
      final c = await boot(gw, _G(() => hold.future));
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
        isFalse,
        reason: 'nothing was persisted for A either',
      );
    },
  );

  test('account changes during the ad with NO listener on the unlock provider: still not credited', () async {
    final gw = _Gw()..as('A');
    final hold = Completer<RewardedAdOutcome>();
    final c = await boot(gw, _G(() => hold.future), watch: false);
    final f = c.read(rewardedCompareRequesterProvider).request();
    await settle();
    gw.as('B');
    await settle();
    hold.complete(RewardedAdOutcome.earned);
    expect(await f, RewardedAdOutcome.accountChanged);
    expect(c.read(compareUnlockEndsAtProvider), isNull);
  });

  test('hung gateway times out as failed, button usable again, late earned ignored', () async {
    final gw = _Gw()..as('A');
    final hold = Completer<RewardedAdOutcome>();
    var calls = 0;
    final c = await boot(
      gw,
      _G(() {
        calls++;
        return calls == 1
            ? hold.future
            : Future.value(RewardedAdOutcome.dismissed);
      }),
      timeout: const Duration(milliseconds: 50),
    );
    final r = c.read(rewardedCompareRequesterProvider);
    expect(await r.request(), RewardedAdOutcome.failed);
    hold.complete(RewardedAdOutcome.earned); // late callback
    await settle();
    expect(c.read(compareUnlockProvider), isFalse);
    expect(
      await r.request(),
      RewardedAdOutcome.dismissed,
      reason: 'not stuck busy',
    );
    expect(calls, 2);
  });

  test('persisted record far in the future (clock set back) is capped at 12h from now', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      CompareUnlockEndsAt.prefsKey:
          'guest|${t0.add(const Duration(days: 30)).millisecondsSinceEpoch}',
    });
    final c = await boot(_Gw(), _G(() async => RewardedAdOutcome.unavailable));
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
      'guest|notanumber',
      'user:Z|${t0.add(const Duration(hours: 1)).millisecondsSinceEpoch}',
    ]) {
      SharedPreferences.setMockInitialValues(<String, Object>{
        CompareUnlockEndsAt.prefsKey: raw,
      });
      final c = await boot(
        _Gw(),
        _G(() async => RewardedAdOutcome.unavailable),
      );
      await settle();
      expect(c.read(compareUnlockEndsAtProvider), isNull, reason: raw);
    }
  });
}
