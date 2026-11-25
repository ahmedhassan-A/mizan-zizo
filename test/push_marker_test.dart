import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/push_display.dart';

/// Fake secure storage: scripted failures per operation, optional per-call delay, and an overlap detector.
class _S implements FlutterSecureStorage {
  _S({this.writeFails = 0, this.deleteFails = 0, this.delayMs = 0});
  int writeFails, deleteFails, delayMs;
  final m = <String, String>{};
  final log = <String>[];
  int _active = 0;
  int maxActive = 0;

  Future<void> _op(String name) async {
    _active++;
    if (_active > maxActive) maxActive = _active;
    if (delayMs > 0) await Future<void>.delayed(Duration(milliseconds: delayMs));
  }

  @override
  Future<void> delete({required String key, dynamic iOptions, dynamic aOptions, dynamic lOptions, dynamic webOptions, dynamic mOptions, dynamic wOptions}) async {
    await _op('delete');
    try {
      log.add('delete');
      if (deleteFails > 0) { deleteFails--; throw Exception('delete fail'); }
      m.remove(key);
    } finally { _active--; }
  }

  @override
  Future<void> write({required String key, required String? value, dynamic iOptions, dynamic aOptions, dynamic lOptions, dynamic webOptions, dynamic mOptions, dynamic wOptions}) async {
    await _op('write');
    try {
      log.add('write:$value');
      if (writeFails > 0) { writeFails--; throw Exception('write fail'); }
      m[key] = value!;
    } finally { _active--; }
  }

  @override
  Future<String?> read({required String key, dynamic iOptions, dynamic aOptions, dynamic lOptions, dynamic webOptions, dynamic mOptions, dynamic wOptions}) async {
    await _op('read');
    try { log.add('read'); return m[key]; } finally { _active--; }
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> swallow(Future<void> f) async { try { await f; } catch (_) {} }

void main() {
  test('direct A to B (no sign-out): ONE failed write must not leave A (fail-first for F-C)', () async {
    final s = _S()..m['push.uid'] = 'A';
    s.writeFails = 1;
    await swallow(setPushUidMarker('B', store: s));
    expect(await readPushUidMarker(store: s), anyOf(isNull, 'B'), reason: 'never the previous account');
  });

  test('one failed write: marker is cleared (drop), then a later update still works', () async {
    final s = _S(writeFails: 1)..m['push.uid'] = 'A';
    await setPushUidMarker('B', store: s);
    expect(s.m['push.uid'], isNull);
    await setPushUidMarker('B', store: s);
    expect(s.m['push.uid'], 'B');
  });

  test('no delete-before-write window: a normal A to B writes once and never deletes', () async {
    final s = _S()..m['push.uid'] = 'A';
    await setPushUidMarker('B', store: s);
    expect(s.log, ['write:B']);
    expect(s.m['push.uid'], 'B');
  });

  test('device-only residual preserved: write fails AND delete fails -> error reaches caller, marker still A (not claimed closed)', () async {
    final s = _S(writeFails: 1, deleteFails: 99)..m['push.uid'] = 'A';
    await expectLater(setPushUidMarker('B', store: s), throwsException);
    expect(s.m['push.uid'], 'A');
  });

  test('sign-out: a single delete (unchanged semantics); failure surfaces to the caller', () async {
    final s = _S()..m['push.uid'] = 'A';
    await setPushUidMarker(null, store: s);
    expect(s.m['push.uid'], isNull);
    expect(s.log, ['delete']);
    final t = _S(deleteFails: 1)..m['push.uid'] = 'A';
    await expectLater(setPushUidMarker(null, store: t), throwsException);
  });

  test('same uid again in this process: skipped (no churn); after a sign-out it writes again', () async {
    final s = _S();
    await setPushUidMarker('A', store: s);
    await setPushUidMarker('A', store: s);
    expect(s.log, ['write:A']);
    await setPushUidMarker(null, store: s);
    await setPushUidMarker('A', store: s);
    expect(s.log, ['write:A', 'delete', 'write:A']);
    expect(s.m['push.uid'], 'A');
  });

  test('skip never hides a stale marker: failed write then same uid retries the write', () async {
    final s = _S(writeFails: 1)..m['push.uid'] = 'A';
    await setPushUidMarker('B', store: s);
    expect(s.m['push.uid'], isNull);
    await setPushUidMarker('B', store: s);
    expect(s.m['push.uid'], 'B');
  });

  test('rapid A then B (slow storage): serialized, no overlapping calls, last wins = B', () async {
    final s = _S(delayMs: 15);
    final f1 = setPushUidMarker('A', store: s);
    final f2 = setPushUidMarker('B', store: s);
    await Future.wait([f1, f2]);
    expect(s.m['push.uid'], 'B');
    expect(s.maxActive, 1, reason: 'storage ops never overlap');
  });

  test('sign-in A queued then immediate sign-out: older write cannot land after the clear', () async {
    final s = _S(delayMs: 15);
    final f1 = setPushUidMarker('A', store: s);
    final f2 = setPushUidMarker(null, store: s);
    await Future.wait([f1, f2]);
    expect(s.m['push.uid'], isNull);
  });

  test('a failed earlier update does not block later ones', () async {
    final s = _S(writeFails: 1, deleteFails: 99);
    await swallow(setPushUidMarker('A', store: s));
    s.deleteFails = 0;
    await setPushUidMarker('B', store: s);
    expect(s.m['push.uid'], 'B');
  });
}
