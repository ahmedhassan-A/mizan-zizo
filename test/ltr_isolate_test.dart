import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/format/numfmt.dart';

void main() {
  test('ltrIsolate wraps a signed amount in LRI/PDI so the sign stays before digits in RTL', () {
    expect(ltrIsolate('+9,400 ج'), '⁦+9,400 ج⁩');
    expect(ltrIsolate('(+12.5%)'), '⁦(+12.5%)⁩');
  });
}
