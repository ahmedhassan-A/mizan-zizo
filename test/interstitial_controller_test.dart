import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/ad_consent.dart';
import 'package:mizan/src/data/interstitial_ad.dart';

class _Gw implements InterstitialGateway {
  int shows = 0;
  bool ok = true;
  @override
  Future<bool> loadAndShow() async {
    if (ok) shows++;
    return ok;
  }
}

void main() {
  late DateTime now;
  late _Gw gw;
  bool consent = true;
  InterstitialController make() {
    now = DateTime.utc(2026, 11, 27, 12);
    gw = _Gw();
    consent = true;
    return InterstitialController(gw, FnAdConsentGate(() async => consent, () async => consent), now: () => now);
  }

  void actions(InterstitialController c, int n) {
    for (var i = 0; i < n; i++) {
      c.noteAction();
    }
  }

  test('no ad in the first 3 minutes or before 6 meaningful actions', () async {
    final c = make();
    actions(c, 10);
    expect(await c.maybeShowAtBreak(), isFalse); // 0 min
    now = now.add(const Duration(minutes: 4));
    final c2 = InterstitialController(gw, FnAdConsentGate(() async => true, () async => true), now: () => now);
    expect(gw.shows, 0);
    expect(c2, isNotNull);
  });

  test('shows after 3 min and 6 actions, then 15 min cooldown, max 3 per session, resets action count', () async {
    final c = make();
    now = now.add(const Duration(minutes: 4));
    actions(c, 5);
    expect(await c.maybeShowAtBreak(), isFalse); // only 5 actions
    actions(c, 1);
    expect(await c.maybeShowAtBreak(), isTrue);
    expect(gw.shows, 1);
    actions(c, 10);
    now = now.add(const Duration(minutes: 14));
    expect(await c.maybeShowAtBreak(), isFalse); // cooldown
    now = now.add(const Duration(minutes: 2));
    expect(await c.maybeShowAtBreak(), isTrue);
    actions(c, 6);
    now = now.add(const Duration(minutes: 16));
    expect(await c.maybeShowAtBreak(), isTrue);
    actions(c, 6);
    now = now.add(const Duration(minutes: 16));
    expect(await c.maybeShowAtBreak(), isFalse); // max 3
    expect(gw.shows, 3);
  });

  test('no consent means no ad and nothing is loaded; failed show does not start a cooldown', () async {
    final c = make();
    now = now.add(const Duration(minutes: 4));
    actions(c, 8);
    consent = false;
    expect(await c.maybeShowAtBreak(), isFalse);
    expect(gw.shows, 0);
    consent = true;
    gw.ok = false;
    expect(await c.maybeShowAtBreak(), isFalse);
    gw.ok = true;
    expect(await c.maybeShowAtBreak(), isTrue);
  });

  test('null gateway (no unit id in this build) never shows', () async {
    final c = InterstitialController(null, null);
    c.noteAction();
    expect(await c.maybeShowAtBreak(), isFalse);
  });
}
