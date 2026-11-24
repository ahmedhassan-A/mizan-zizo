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
}
