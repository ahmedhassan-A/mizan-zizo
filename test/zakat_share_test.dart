import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_share.dart';

/// تكوين محتوى بطاقة مشاركة الزكاة عند كل تركيبة إظهار/إخفاء (19.4).
void main() {
  final format = MizanFormat(MizanNumerals.latn);

  ZakatResult sample({required bool reached}) => ZakatResult(
        gold: ZakatBagResult(
          pureGrams: Decimal.parse('100'),
          nisabGrams: Decimal.parse('85'),
          reached: true,
          valueEgp: Decimal.parse('400000'),
        ),
        silver: ZakatBagResult(
          pureGrams: Decimal.zero,
          nisabGrams: Decimal.parse('595'),
          reached: false,
          valueEgp: Decimal.zero,
        ),
        cashValueEgp: Decimal.parse('50000'),
        cashNisabEgp: Decimal.parse('340000'),
        cashReached: false,
        totalWealthEgp: Decimal.parse('450000'),
        zakatableEgp: Decimal.parse('450000'),
        dueEgp: reached ? Decimal.parse('11250') : Decimal.zero,
        reached: reached,
        nisabValueEgp: Decimal.parse('340000'),
      );

  final date = DateTime.utc(2026, 11, 22);

  test('الافتراضي: إجمالي المال ظاهر وتفصيل الباقات مخفي', () {
    final lines = zakatShareLines(sample(reached: true),
        showWealth: true, showBags: false, format: format, date: date);
    expect(lines.any((l) => l.contains('إجمالي المال')), isTrue);
    expect(lines.any((l) => l.contains('ذهب خالص')), isFalse);
    expect(lines.any((l) => l.contains('النصاب')), isTrue);
    expect(lines.any((l) => l.contains('الزكاة المستحقة')), isTrue);
    expect(lines[lines.length - 2], 'التاريخ: 2026/11/22');
    expect(lines.last, contains('الحول'));
  });

  test('إخفاء المال وإظهار الباقات', () {
    final lines = zakatShareLines(sample(reached: true),
        showWealth: false, showBags: true, format: format, date: date);
    expect(lines.any((l) => l.contains('إجمالي المال')), isFalse);
    expect(lines.any((l) => l.contains('ذهب خالص')), isTrue);
    expect(lines.any((l) => l.contains('فضة خالصة')), isTrue);
    expect(lines.any((l) => l.contains('نقد')), isTrue);
  });

  test('إخفاء الاثنين يبقي المستحق والنصاب والتاريخ فقط', () {
    final lines = zakatShareLines(sample(reached: true),
        showWealth: false, showBags: false, format: format, date: date);
    expect(lines.length, 4); // المستحق والنصاب والتاريخ + تنبيه الحول
  });

  test('دون النصاب: جملة عدم الاستحقاق لا رقم زكاة', () {
    final lines = zakatShareLines(sample(reached: false),
        showWealth: true, showBags: false, format: format, date: date);
    expect(lines.any((l) => l.contains('لا زكاة مستحقة')), isTrue);
    expect(lines.any((l) => l.contains('الزكاة المستحقة:')), isFalse);
  });

  test('المبالغ الكسرية تظهر بخانتين في كل فرع للبطاقة ولا تتقرب لجنيه صحيح', () {
    final r = ZakatResult(
      gold: ZakatBagResult(
          pureGrams: Decimal.parse('100.125'), nisabGrams: Decimal.parse('85'), reached: true, valueEgp: Decimal.parse('417960.50')),
      silver: ZakatBagResult(
          pureGrams: Decimal.parse('3.5'), nisabGrams: Decimal.parse('595'), reached: false, valueEgp: Decimal.parse('161.25')),
      cashValueEgp: Decimal.parse('1000.10'),
      cashNisabEgp: Decimal.parse('355265.75'),
      cashReached: false,
      totalWealthEgp: Decimal.parse('419121.85'),
      zakatableEgp: Decimal.parse('419121.85'),
      dueEgp: Decimal.parse('10478.04625'),
      reached: true,
      nisabValueEgp: Decimal.parse('355265.75'),
    );
    final text = zakatShareLines(r, showWealth: true, showBags: true, format: format, date: DateTime(2026, 11, 22)).join('\n');
    for (final v in ['419,121.85 ج', '417,960.50 ج', '161.25 ج', '1,000.10 ج', '355,265.75 ج', '10,478.05 ج']) {
      expect(text, contains(v), reason: v);
    }
    expect(text, isNot(contains('355,266')));
    expect(text, isNot(contains('10,478 ج')));
  });
}
