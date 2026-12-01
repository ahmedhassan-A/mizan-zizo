import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/money/money.dart';

void main() {
  test(
    'money input: strict gate, 6 decimals, below the server column limit',
    () {
      expect(parseMoneyInput('1500.25'), Decimal.parse('1500.25'));
      expect(parseMoneyInput('0'), Decimal.zero);
      expect(parseMoneyInput('١٢٣٫٥'), Decimal.parse('123.5'));
      expect(parseMoneyInput('1e5'), isNull, reason: 'scientific notation');
      expect(parseMoneyInput('-5'), isNull);
      expect(
        parseMoneyInput('1.1234567'),
        isNull,
        reason: 'more than 6 decimals',
      );
      expect(parseMoneyInput('999999999'), Decimal.parse('999999999'));
      expect(parseMoneyInput('1000000000'), isNull);
      expect(
        parseMoneyInput('999999999999999'),
        isNull,
        reason: 'would overflow numeric(18,6) on the server',
      );
    },
  );
  test('grams input: above zero, 6 decimals, at most 100000', () {
    expect(parseGramsInput('8'), Decimal.fromInt(8));
    expect(parseGramsInput('0'), isNull);
    expect(parseGramsInput('100000'), Decimal.fromInt(100000));
    expect(parseGramsInput('100001'), isNull);
    expect(parseGramsInput('2e3'), isNull);
    expect(parseGramsInput('0.0000001'), isNull);
  });
}
