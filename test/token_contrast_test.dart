import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/theme/tokens.dart';

double _lin(int c) {
  final v = c / 255;
  return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
}

double _lum(Color c) => 0.2126 * _lin((c.r * 255).round()) + 0.7152 * _lin((c.g * 255).round()) + 0.0722 * _lin((c.b * 255).round());

double ratio(Color fg, Color bg) {
  final a = _lum(fg), b = _lum(bg);
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
}

void main() {
  for (final entry in {'dark': MizanPalette.dark, 'light': MizanPalette.light}.entries) {
    final p = entry.value;
    final fgs = {'text': p.text, 'muted': p.muted, 'faint': p.faint, 'gold': p.gold, 'up': p.up, 'down': p.down, 'warn': p.warn};
    final bgs = {'bg': p.bg, 'surface': p.surface, 'surface2': p.surface2};
    test('${entry.key}: normal text colours reach WCAG AA 4.5:1 on every surface', () {
      for (final f in fgs.entries) {
        for (final b in bgs.entries) {
          expect(ratio(f.value, b.value), greaterThanOrEqualTo(4.5), reason: '${entry.key} ${f.key} on ${b.key}');
        }
      }
    });
  }
}
