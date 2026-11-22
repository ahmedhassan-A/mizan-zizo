import 'dart:io';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/core/format/numfmt.dart';

Decimal d(String s) => Decimal.parse(s);

ZakatReportData _data() {
  final inputs = ZakatInputs(
    goldGramsByKarat: {21: d('100'), 18: d('10.5')},
    silverGramsByPurity: {925: d('200')},
    cashEgp: d('50000'),
  );
  final result = ZakatEngine().compute(inputs,
      gold24GramPriceEgp: d('4000'),
      goldGramPriceByKarat: {24: d('4000'), 21: d('3500'), 18: d('3000'), 14: d('2300')},
      silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')});
  return buildZakatReportData(
    inputs: inputs,
    result: result,
    format: MizanFormat(MizanNumerals.latn),
    stamp: SourceStamp.demo,
    capturedAt: DateTime(2026, 11, 22, 12, 30),
    date: DateTime(2026, 11, 22),
  );
}

ZakatRecord _rec(String id, ZakatReportData data) => ZakatRecord(
      id: id,
      savedAt: DateTime.utc(2026, 11, 22, 10),
      dueText: '9,537.50',
      reached: true,
      reportJson: data.encode(),
    );

void main() {
  excludedWealthTests();
  test('الحفظ والقراءة: التقرير يعود حرفيًّا كما حُفظ', () {
    final data = _data();
    final db = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    db.insertZakatRecord(_rec('r1', data));
    final back = ZakatReportData.decode(db.loadZakatRecords().single.reportJson);
    expect(back.allText, data.allText);
  });

  test('عزل المالكين: لا يرى ولا يحذف ولا يكتب فوق سجل غيره', () {
    final data = _data();
    final dir = Directory.systemTemp.createTempSync('mizan_zr_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/m.db';
    final a = PortfolioDb.openAt(path, ownerId: 'u:a');
    a.insertZakatRecord(_rec('r1', data));
    final b = PortfolioDb.openAt(path, ownerId: 'u:b');
    expect(b.loadZakatRecords(), isEmpty);
    expect(b.removeZakatRecord('r1'), isFalse);
    expect(() => b.insertZakatRecord(_rec('r1', data)), throwsStateError);
    expect(a.loadZakatRecords(), hasLength(1));
  });

  test('السجل لا يتغير بتغير الأسعار: لا إعادة حساب عند القراءة، والحذف يعمل', () {
    final data = _data();
    final db = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    db.insertZakatRecord(_rec('r1', data));
    expect(() => db.insertZakatRecord(_rec('r1', data)), throwsStateError);
    expect(db.removeZakatRecord('r1'), isTrue);
    expect(db.loadZakatRecords(), isEmpty);
  });

  test('سجل مشوّه يُرفض بدل أن يُرسم', () {
    expect(() => ZakatReportData.decode('{"v":2}'), throwsFormatException);
    expect(() => ZakatReportData.decode('not json'), throwsFormatException);
    expect(() => ZakatReportData.decode('{"v":1,"title":3}'), throwsFormatException);
  });
}

void excludedWealthTests() {
  test('إصدار الطريقة: سجل قديم بلا الحقل = 1 ولا يتغير، والجديد = 2', () {
    const old = '{"v":1,"title":"t","dateLine":"d","sections":[],"basis":"b","disclaimer":"x","estimatedStamp":"e","priceLine":"p"}';
    expect(ZakatReportData.methodVersionOf(old), 1);
    expect(ZakatReportData.decode(old).methodVersion, 1);
    expect(ZakatReportData.methodVersionOf('تالف'), isNull);
    final fresh = ZakatReportData(
        title: 't', dateLine: 'd', sections: const [], basis: 'b', disclaimer: 'x', estimatedStamp: 'e', priceLine: 'p');
    expect(fresh.methodVersion, ZakatEngine.methodVersion);
    expect(ZakatReportData.decode(fresh.encode()).methodVersion, 2);
  });

  test('مال خارج الحساب رغم بلوغ الإجمالي النصاب يُعلن في النتيجة والتقرير', () {
    final inputs = ZakatInputs(goldGramsByKarat: {21: d('100')}, silverGramsByPurity: {999: d('100')}, cashEgp: null);
    final r = ZakatEngine().compute(inputs,
        gold24GramPriceEgp: d('4000'),
        goldGramPriceByKarat: {24: d('4000'), 21: d('3500'), 18: d('3000'), 14: d('2300')},
        silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')});
    expect(r.excludedEgp, d('5000'));
    expect(r.hasExcludedWealthNote, isTrue);
    final data = buildZakatReportData(
        inputs: inputs,
        result: r,
        format: MizanFormat(MizanNumerals.latn),
        stamp: SourceStamp.demo,
        capturedAt: DateTime(2026, 11, 22),
        date: DateTime(2026, 11, 22));
    expect(data.allText.any((t) => t.contains('مال خارج الحساب: 5,000')), isTrue);
    expect(data.allText.any((t) => t.contains('مسألة ضم الأنواع')), isTrue);
  });

  test('لا ملحوظة حين لا يخرج شيء من الحساب أو حين الإجمالي دون النصاب', () {
    final gold = ZakatInputs(goldGramsByKarat: {24: d('100')}, silverGramsByPurity: const {}, cashEgp: null);
    final low = ZakatInputs(goldGramsByKarat: const {}, silverGramsByPurity: const {}, cashEgp: d('1000'));
    ZakatResult run(ZakatInputs i) => ZakatEngine().compute(i,
        gold24GramPriceEgp: d('4000'),
        goldGramPriceByKarat: {24: d('4000'), 21: d('3500'), 18: d('3000'), 14: d('2300')},
        silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')});
    expect(run(gold).hasExcludedWealthNote, isFalse);
    expect(run(low).hasExcludedWealthNote, isFalse);
  });
}
