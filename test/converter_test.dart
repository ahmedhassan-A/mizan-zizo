import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/converter/converter_screen.dart';

void main() {
  final rates = {'USD': Decimal.parse('50'), 'SAR': Decimal.parse('12.5')};
  Decimal? r(String c) => rates[c];
  test('USD to EGP and back', () {
    expect(convertAmount(Decimal.parse('100'), 'USD', 'EGP', r), Decimal.parse('5000'));
    expect(convertAmount(Decimal.parse('5000'), 'EGP', 'USD', r), Decimal.parse('100'));
  });
  test('cross rate goes through EGP', () {
    expect(convertAmount(Decimal.parse('10'), 'USD', 'SAR', r), Decimal.parse('40'));
  });
  test('same currency is identity, missing rate is null, never a guess', () {
    expect(convertAmount(Decimal.parse('7'), 'USD', 'USD', r), Decimal.parse('7'));
    expect(convertAmount(Decimal.parse('7'), 'EUR', 'EGP', r), isNull);
    expect(convertAmount(Decimal.parse('7'), 'EGP', 'EUR', r), isNull);
  });
  test('zero, negative, huge and tiny amounts', () {
    expect(convertAmount(Decimal.zero, 'USD', 'EGP', r), Decimal.zero);
    expect(convertAmount(Decimal.parse('-1'), 'USD', 'EGP', r), isNull);
    expect(convertAmount(Decimal.parse('999999999999999999'), 'USD', 'EGP', r), Decimal.parse('49999999999999999950'));
    expect(convertAmount(Decimal.parse('0.000001'), 'USD', 'EGP', r), Decimal.parse('0.00005'));
  });
  test('non-finite or garbage text never parses to a number', () {
    for (final t in ['NaN', 'Infinity', '-Infinity', '', '1.2.3', 'abc']) {
      expect(Decimal.tryParse(t), isNull, reason: t);
    }
  });
  test('zero target rate is refused, no division by zero', () {
    expect(convertAmount(Decimal.one, 'EGP', 'USD', (c) => Decimal.zero), isNull);
  });
  test('rounding of a repeating cross rate is bounded, not exact', () {
    final v = convertAmount(Decimal.one, 'EGP', 'USD', (c) => Decimal.parse('3'))!;
    expect(v.scale <= 8, isTrue);
  });
}
