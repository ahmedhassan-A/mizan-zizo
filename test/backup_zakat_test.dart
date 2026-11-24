import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/pricing/models.dart';

Decimal d(String s) => Decimal.parse(s);
final now = DateTime.utc(2026, 11, 22, 12);

ZakatRecord rec(String id, String gold) {
  final inputs = ZakatInputs(goldGramsByKarat: {21: d(gold)}, silverGramsByPurity: const {}, cashEgp: null);
  final result = ZakatEngine().compute(inputs,
      gold24GramPriceEgp: d('4000'),
      goldGramPriceByKarat: {24: d('4000'), 21: d('3500'), 18: d('3000'), 14: d('2300')},
      silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')});
  final data = buildZakatReportData(
      inputs: inputs,
      result: result,
      format: MizanFormat(MizanNumerals.latn),
      stamp: SourceStamp.demo,
      capturedAt: DateTime(2026, 11, 22, 12, 30),
      date: DateTime(2026, 11, 22));
  return ZakatRecord(
      id: id, savedAt: DateTime.utc(2026, 11, 22, 10), dueText: 'x', reached: result.reached, reportJson: data.encode());
}

/// ملف v1 حقيقي الشكل: بلا حقل سجلات الزكاة وببصمته الصحيحة.
String v1File() {
  final payload = {'bags': [], 'goals': [], 'sales': [], 'alerts': []};
  final sum = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
  return jsonEncode({
    'format': jsonDecode(encodeBackup(const BackupSnapshot(), now: now))['format'],
    'formatVersion': 1,
    'createdAt': now.toIso8601String(),
    'counts': {'bags': 0, 'goals': 0, 'sales': 0, 'alerts': 0},
    'checksum': sum,
    'payload': payload,
  });
}

void main() {
  zakatCapTests();
  test('النسخة v2 تحمل سجلات الزكاة وتعيدها حرفيًّا (استبدال ودمج)', () {
    final a = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    a.insertZakatRecord(rec('r1', '100'));
    a.insertZakatRecord(rec('r2', '120'));
    final text = encodeBackup(readSnapshot(a), now: now);
    final root = jsonDecode(text) as Map<String, dynamic>;
    expect(root['formatVersion'], 3);
    expect((root['counts'] as Map)['zakatRecords'], 2);
    final file = decodeBackup(text);
    expect(file.snapshot.zakatRecords, hasLength(2));

    final b = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    b.insertZakatRecord(rec('r1', '999')); // محلي مختلف بنفس المعرف
    applyRestore(b, file.snapshot, RestoreMode.merge);
    expect(b.loadZakatRecords().map((r) => r.id).toSet(), {'r1', 'r2'});
    // السجل ثابت: الدمج يُبقي المحلي ولا يكتب فوقه.
    expect(b.loadZakatRecords().firstWhere((r) => r.id == 'r1').reportJson, rec('r1', '999').reportJson);

    applyRestore(b, file.snapshot, RestoreMode.replace);
    expect(b.loadZakatRecords().firstWhere((r) => r.id == 'r1').reportJson, rec('r1', '100').reportJson);
  });

  test('ملف v1 يُقرأ، والاستبدال به لا يمسح سجلات الزكاة المحلية', () {
    final file = decodeBackup(v1File());
    expect(file.snapshot.hasZakatRecords, isFalse);
    final db = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    db.insertZakatRecord(rec('r1', '100'));
    final prev = previewRestore(readSnapshot(db), file.snapshot);
    expect(prev.removedOnReplace.containsKey('zakatRecords'), isFalse);
    applyRestore(db, file.snapshot, RestoreMode.replace);
    expect(db.loadZakatRecords(), hasLength(1));
  });

  test('سجل زكاة تالف داخل ملف بخانة صحيحة البصمة يُرفض كله ولا يكتب شيئًا', () {
    final a = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    a.insertZakatRecord(rec('r1', '100'));
    final root = jsonDecode(encodeBackup(readSnapshot(a), now: now)) as Map<String, dynamic>;
    final payload = root['payload'] as Map<String, dynamic>;
    ((payload['zakatRecords'] as List).first as Map)['reportJson'] = '{"v":9}';
    root['checksum'] = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    expect(() => decodeBackup(jsonEncode(root)), throwsA(isA<BackupFormatException>()));
  });

  test('فشل وسط استعادة replace يرجع السجلات كما كانت', () {
    final db = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    db.insertZakatRecord(rec('r1', '100'));
    final bad = BackupSnapshot(zakatRecords: [rec('n1', '10'), rec('n1', '11')]); // معرف مكرر يفشل
    expect(() => applyRestore(db, bad, RestoreMode.replace), throwsStateError);
    expect(db.loadZakatRecords().map((r) => r.id), ['r1']);
    expect(db.connection.autocommit, isTrue);
  });
}

void zakatCapTests() {
  String padded(String id, int pad) {
    final m = jsonDecode(rec(id, '100').reportJson) as Map<String, dynamic>;
    m['pad'] = 'x' * pad;
    return jsonEncode(m);
  }

  test('سجل زكاة أكبر من 64KB في الملف يُرفض كله ولا يمس المحلي', () {
    final a = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    a.insertZakatRecord(rec('r1', '100'));
    final text = encodeBackup(readSnapshot(a), now: now);
    final root = jsonDecode(text) as Map<String, dynamic>;
    final payload = root['payload'] as Map<String, dynamic>;
    payload['zakatRecords'] = [
      {'id': 'big', 'savedAt': '2026-11-22T10:00:00.000Z', 'dueText': 'x', 'reached': true, 'reportJson': padded('big', 70000)}
    ];
    root['checksum'] = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    expect(() => decodeBackup(jsonEncode(root)),
        throwsA(isA<BackupFormatException>().having((e) => e.toString(), 'msg', contains('أكبر من الحد'))));
  });

  test('عدة تقارير 60KB مقبولة محليًّا، وفوق 64KB يرفضها الحفظ المحلي والاستعادة المباشرة بلا تلف', () {
    final db = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    for (var i = 0; i < 3; i++) {
      db.insertZakatRecord(ZakatRecord(
          id: 'ok$i', savedAt: DateTime.utc(2026, 11, 22), dueText: 'x', reached: true, reportJson: padded('ok$i', 60000)));
    }
    expect(db.loadZakatRecords(), hasLength(3));
    final tooBig = ZakatRecord(
        id: 'big', savedAt: DateTime.utc(2026, 11, 22), dueText: 'x', reached: true, reportJson: padded('big', 70000));
    expect(() => db.insertZakatRecord(tooBig), throwsStateError);
    final snap = BackupSnapshot(zakatRecords: [tooBig], hasZakatRecords: true);
    expect(() => applyRestore(db, snap, RestoreMode.replace), throwsA(anything));
    expect(db.loadZakatRecords().map((r) => r.id).toSet(), {'ok0', 'ok1', 'ok2'}, reason: 'local data intact');
  });
}
