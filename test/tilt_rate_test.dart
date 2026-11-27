import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/theme/tilt.dart';

/// قياس عدد مرات إعادة الرسم (نشر قيمة جديدة) في الثانية: الخوارزمية السابقة (d3259a0) مقابل الحالية.
int _old(List<List<double>> s) {
  double bx = 0, by = 0, fx = 0, fy = 0;
  var seeded = false;
  var off = Offset.zero;
  var n = 0;
  for (final v in s) {
    if (!seeded) {
      bx = fx = v[0];
      by = fy = v[1];
      seeded = true;
    }
    fx += (v[0] - fx) * 0.25;
    fy += (v[1] - fy) * 0.25;
    bx += (fx - bx) * 0.01;
    by += (fy - by) * 0.01;
    final next = Offset(((fx - bx) / 4).clamp(-1.0, 1.0), ((fy - by) / 4).clamp(-1.0, 1.0));
    if ((next - off).distance >= 0.02) {
      off = next;
      n++;
    }
  }
  return n;
}

int _new(List<List<double>> s) {
  final t = MizanTilt.instance;
  t.resetForTest();
  var n = 0;
  void l() => n++;
  t.offset.addListener(l);
  var ms = 0;
  t.clock = () => DateTime.fromMillisecondsSinceEpoch(1000000 + ms);
  for (final v in s) {
    ms += 66;
    t.feed(v);
  }
  t.offset.removeListener(l);
  return n;
}

void main() {
  test('held still (hand tremor) and slow sway: publish counts old vs new', () {
    final r = math.Random(7);
    double g() => (r.nextDouble() + r.nextDouble() + r.nextDouble() - 1.5) * 0.24; // ~0.12 m/s2 noise
    const hz = 15, secs = 60;
    List<List<double>> still() => [for (var i = 0; i < hz * secs; i++) [g(), 6 + g(), 7 + g()]];
    List<List<double>> sway() => [
          for (var i = 0; i < hz * secs; i++)
            [0.6 * math.sin(2 * math.pi * 0.5 * i / hz) + g(), 6 + g(), 7 + g()]
        ];
    final a = still(), b = sway();
    // ignore: avoid_print
    print('held still: old=${_old(a)} new=${_new(a)} updates / 60 s (15 Hz sensor)');
    // ignore: avoid_print
    print('slow sway : old=${_old(b)} new=${_new(b)} updates / 60 s');
    expect(_new(a), lessThanOrEqualTo(_old(a)));
    expect(_new(a), lessThan(30));
  });
}
