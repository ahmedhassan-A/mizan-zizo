import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/entry_hint.dart';
import 'package:mizan/src/core/money/money.dart';

Decimal d(String s) => Decimal.parse(s);

void main() {
  group('shared human-entry parser: comma is thousands only, ambiguity rejected', () {
    test('ambiguous comma is rejected, never read as 15 / 150 / 5', () {
      for (final s in ['1,5', '1,50', '0,5', '12,5', '1,5.5', '0,500', '00,500', '0,050', '0,125']) {
        expect(parsePositiveDecimal(s), isNull, reason: s);
        expect(parseGreaterThanZero(s), isNull, reason: s);
        expect(hasAmbiguousComma(s), isTrue, reason: s);
      }
    });
    test('valid grouping, dot decimals and Arabic separators keep working', () {
      expect(parsePositiveDecimal('1,000'), d('1000'));
      expect(parsePositiveDecimal('12,345,678'), d('12345678'));
      expect(parsePositiveDecimal('1,500.5'), d('1500.5'));
      expect(parsePositiveDecimal('1.5'), d('1.5'));
      expect(parsePositiveDecimal('1.500'), d('1.5'));
      expect(parsePositiveDecimal('0'), Decimal.zero);
      expect(parsePositiveDecimal('٣٫٥'), d('3.5'));
      expect(parsePositiveDecimal('١٬٥٠٠'), d('1500'));
      expect(parsePositiveDecimal('١٫٥'), d('1.5'));
      for (final s in ['1,000', '1.5', '٣٫٥', '1,500.5', '']) {
        expect(hasAmbiguousComma(s), isFalse, reason: s);
      }
    });
    test('other malformed commas stay rejected', () {
      for (final s in [',5', '1,23,456', '1.5,000', '1,,000', '1,0000']) {
        expect(parsePositiveDecimal(s), isNull, reason: s);
      }
    });
    test('machine path: num.toString from vendor JSON never contains a comma', () {
      for (final n in [2600.5, 52.1234, 1e7, 0.5]) {
        expect(parsePositiveDecimal(n.toString()), isNotNull, reason: '$n');
      }
    });
    test('hint helper returns a message only for ambiguity', () {
      expect(ambiguousCommaError('1,5'), contains('1.5'));
      expect(ambiguousCommaError('1,500'), isNull);
      expect(ambiguousCommaError('abc'), isNull);
    });
  });
}
