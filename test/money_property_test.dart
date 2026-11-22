import 'dart:math';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/format/numfmt.dart';

/// فحوص عشوائية بذرة ثابتة (بلا اعتماد جديد): أي فشل يُعاد بنفس البذرة.
Decimal _parse(String shown) =>
    Decimal.parse(shown.replaceAll(' ج', '').replaceAll(',', ''));

void main() {
  const seed = 20261123;
  final fmt = MizanFormat(MizanNumerals.latn);

  test('egpExact: any value with <=2 decimals round-trips exactly (seed $seed)', () {
    final rnd = Random(seed);
    for (var i = 0; i < 5000; i++) {
      final cents = rnd.nextInt(2000000000) * (rnd.nextBool() ? 1 : -1);
      final v = (Decimal.fromInt(cents) / Decimal.fromInt(100)).toDecimal();
      final shown = fmt.egpExact(v);
      expect(_parse(shown), v, reason: 'i=$i v=$v shown=$shown');
    }
  });

  test('egpExact: fractional value never shown as an integer; integer never gets decimals', () {
    final rnd = Random(seed + 1);
    for (var i = 0; i < 3000; i++) {
      final whole = rnd.nextInt(1000000);
      final cents = 1 + rnd.nextInt(99);
      final frac = Decimal.parse('$whole.${cents.toString().padLeft(2, '0')}');
      expect(fmt.egpExact(frac), contains('.'), reason: '$frac');
      expect(fmt.egpExact(Decimal.fromInt(whole)), isNot(contains('.')), reason: '$whole');
    }
  });

  test('egpExact on 3+ decimals: shown value differs from input by under half a cent', () {
    final rnd = Random(seed + 2);
    for (var i = 0; i < 3000; i++) {
      final v = Decimal.parse('${rnd.nextInt(100000)}.${rnd.nextInt(1000).toString().padLeft(3, '0')}');
      final diff = (_parse(fmt.egpExact(v)) - v).abs();
      expect(diff <= Decimal.parse('0.005'), isTrue, reason: '$v diff=$diff');
    }
  });
}
