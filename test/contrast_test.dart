import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/theme/tokens.dart';

double _lin(double c) => c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
double _lum(Color c) => 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);
double ratio(Color a, Color b) {
  final la = _lum(a), lb = _lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  // 5.4: WCAG AA (4.5:1) على كل خلفيات الأسطح، محسوبة من رموز الألوان نفسها.
  final themes = {'dark': MizanPalette.dark, 'light': MizanPalette.light};
  for (final t in themes.entries) {
    final p = t.value;
    final bgs = {'bg': p.bg, 'surface': p.surface, 'surface2': p.surface2};
    final fgs = {
      'text': p.text,
      'muted': p.muted,
      'faint': p.faint,
      'gold': p.gold,
      'silver': p.silver,
      'up': p.up,
      'down': p.down,
      'warn': p.warn,
      'info': p.info,
    };
    test('contrast ${t.key}: every text token reaches AA (4.5:1) on every surface', () {
      final fails = <String>[];
      for (final f in fgs.entries) {
        for (final b in bgs.entries) {
          final r = ratio(f.value, b.value);
          if (r < 4.5) fails.add('${f.key}/${b.key}: ${r.toStringAsFixed(2)}');
        }
      }
      expect(fails, isEmpty);
    });
    test('contrast ${t.key}: text on the gold fill (filled buttons, selected segments)', () {
      expect(ratio(p.onGold, p.gold), greaterThanOrEqualTo(4.5));
    });
  }
}
