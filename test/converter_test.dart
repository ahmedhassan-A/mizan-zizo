import 'package:mizan/src/features/converter/amount_parse.dart';
import 'package:mizan/src/features/more/account_panel.dart';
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

  group('parseConverterAmount', () {
    AmountParse pa(String s) => parseConverterAmount(s);
    test('plain, thousands and Arabic-Indic digits', () {
      expect(pa('100').value, Decimal.parse('100'));
      expect(pa('1,000').value, Decimal.parse('1000'));
      expect(pa('12,345,678.5').value, Decimal.parse('12345678.5'));
      expect(pa('١٢٣').value, Decimal.parse('123'));
      expect(pa('۱۲۳').value, Decimal.parse('123'));
      expect(pa('١٫٥').value, Decimal.parse('1.5'));
      expect(pa('١٬٠٠٠').value, Decimal.parse('1000'));
    });
    test('an ambiguous comma is refused, never read as 15 or 150', () {
      expect(pa('1,5').kind, AmountParseKind.ambiguous);
      expect(pa('1,50').kind, AmountParseKind.ambiguous);
      expect(pa('1,5').value, isNull);
    });
    test('a leading-zero comma group (0,500 / 0,050 / 00,500 / 0,125) is refused, never read as 500 / 50 / 125', () {
      for (final s in ['0,500', '0,050', '00,500', '0,125', '0,5']) {
        expect(pa(s).kind, AmountParseKind.ambiguous, reason: s);
        expect(pa(s).value, isNull, reason: s);
      }
      expect(pa('0.500').value, Decimal.parse('0.5'));
      expect(pa('1,500').value, Decimal.parse('1500'));
    });
    test('1,500 is pinned as one thousand five hundred (comma = thousands only), 1.500 stays 1.5', () {
      expect(pa('1,500').value, Decimal.parse('1500'));
      expect(pa('1.500').value, Decimal.parse('1.5'));
      expect(pa('1,500.5').value, Decimal.parse('1500.5'));
    });
    test('malformed input is invalid, empty is empty', () {
      expect(pa('').kind, AmountParseKind.empty);
      expect(pa('  ').kind, AmountParseKind.empty);
      expect(pa('.').kind, AmountParseKind.invalid);
      expect(pa('1.2.3').kind, AmountParseKind.invalid);
      expect(pa('1,23,456').kind, AmountParseKind.invalid);
      expect(pa('1.5,000').kind, AmountParseKind.invalid);
      expect(pa(',5').kind, AmountParseKind.invalid);
      expect(pa('abc').kind, AmountParseKind.invalid);
      expect(pa('-5').kind, AmountParseKind.invalid);
    });
  });

  test('delete-account confirm word: Arabic always, English word only in English mode', () {
    expect(DeleteAccountDialog.accepts('احذف', english: false), isTrue);
    expect(DeleteAccountDialog.accepts('احذف', english: true), isTrue);
    expect(DeleteAccountDialog.accepts('DELETE', english: true), isTrue);
    expect(DeleteAccountDialog.accepts(' delete ', english: true), isTrue);
    expect(DeleteAccountDialog.accepts('DELETE', english: false), isFalse);
    expect(DeleteAccountDialog.accepts('', english: true), isFalse);
  });
}
