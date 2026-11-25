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
  pgRenderParityTests();
  pgRenderModelTests();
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

  test('عدة تقارير 35KB مقبولة محليًّا، وفوق 64KB يرفضها الحفظ المحلي والاستعادة المباشرة بلا تلف', () {
    final db = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    for (var i = 0; i < 3; i++) {
      db.insertZakatRecord(ZakatRecord(
          id: 'ok$i', savedAt: DateTime.utc(2026, 11, 22), dueText: 'x', reached: true, reportJson: padded('ok$i', 35000)));
    }
    expect(db.loadZakatRecords(), hasLength(3));
    final tooBig = ZakatRecord(
        id: 'big', savedAt: DateTime.utc(2026, 11, 22), dueText: 'x', reached: true, reportJson: padded('big', 70000));
    expect(() => db.insertZakatRecord(tooBig), throwsStateError);
    final snap = BackupSnapshot(zakatRecords: [tooBig], hasZakatRecords: true);
    expect(() => applyRestore(db, snap, RestoreMode.replace), throwsA(anything));
    expect(db.loadZakatRecords().map((r) => r.id).toSet(), {'ok0', 'ok1', 'ok2'}, reason: 'local data intact');
  });

  test('JSON صالح كثيف الفواصل: المضغوط داخل 40KB لكن jsonb يعيد تنسيقه أكبر؛ الحدّان معًا يمنعان الفشل في الخادم', () {
    // مصفوفة أصفار: كل عنصر "0," = 2 بايت مضغوط و3 بعد إعادة التنسيق (أسوأ نسبة 1.5).
    String dense(int n) {
      final m = jsonDecode(rec('d', '100').reportJson) as Map<String, dynamic>;
      m['z'] = List.filled(n, 0);
      return jsonEncode(m);
    }

    final atLimit = dense(20000); // ~40KB مضغوط
    final compact = utf8.encode(atLimit).length;
    final rendered = pgJsonbRenderedBytes(atLimit);
    expect(rendered, greaterThan(compact));
    expect(rendered, lessThan(65536), reason: 'ما يمر من العميل لا يتخطى قيد الخادم 64KB');
    // لو مرّ المضغوط فقط وفشل المُعاد تنسيقه، نرفض محليًّا:
    expect(zakatReportWithinCaps(dense(19000)), isTrue);
    expect(zakatReportWithinCaps(dense(21000)), isFalse);
    // أرقام بأُس تتمدد في numeric: لا تمر.
    final m = jsonDecode(rec('e', '100').reportJson) as Map<String, dynamic>;
    m['x'] = List.filled(6000, 1e30);
    expect(zakatReportWithinCaps(jsonEncode(m)), isFalse);
    expect(rendered <= kMaxZakatReportRenderedBytes || !zakatReportWithinCaps(atLimit), isTrue);
  });

  test('encodeBackup يفشل بوضوح مع سجل زكاة قديم كبير، ولا يستبعد شيئًا ولا يمس المحلي', () {
    final db = PortfolioDb.openAt(':memory:', ownerId: 'u:a');
    db.connection.execute(
        'INSERT INTO zakat_records (id, owner_id, saved_at, due_text, reached, report_json) VALUES (?, ?, ?, ?, ?, ?)',
        ['legacy', 'u:a', '2026-11-01T00:00:00.000Z', 'x', 1, padded('legacy', 90000)]);
    db.insertZakatRecord(rec('r1', '100'));
    expect(() => encodeBackup(readSnapshot(db), now: now),
        throwsA(isA<BackupFormatException>().having((e) => e.message, 'msg', contains('أكبر من الحد'))));
    expect(db.loadZakatRecords().map((r) => r.id).toSet(), {'legacy', 'r1'});
  });

  test('أرقام التقرير: العشرية والأُسّية والأصفار اللاحقة والأعداد الضخمة تُرفض (لا نفترض تطابق Postgres numeric)', () {
    String withRaw(String raw) {
      final j = rec('n', '100').reportJson;
      return j.substring(0, j.length - 1) + ',"x":$raw}';
    }

    expect(zakatReportWithinCaps(withRaw('5')), isTrue);
    for (final raw in ['1.50', '1.0', '1e30', '1E-7', '12345678901234567890', '-0.0', '9007199254740993']) {
      expect(zakatReportWithinCaps(withRaw(raw)), isFalse, reason: raw);
    }
    expect(zakatReportWithinCaps(rec('n', '100').reportJson), isTrue, reason: 'تقرير حقيقي سليم');
  });

  // عقد: toJson لتقرير الزكاة نصوص وأعداد صحيحة صغيرة فقط. إضافة حقل رقمي عشري/أُسّي/ضخم تكسر هذا الاختبار عمدًا
  // لأن zakatReportWithinCaps يرفض غير الصحيح (لا نفترض تطابق Postgres numeric)؛ حدّث السقف والاختبار معًا.
  test('عقد أرقام تقرير الزكاة: لا أرقام عشرية ولا ضخمة في toJson', () {
    void walk(Object? v) {
      if (v is double) fail('رقم عشري في التقرير: $v');
      if (v is int) expect(v.abs() <= 1000000, isTrue);
      if (v is List) v.forEach(walk);
      if (v is Map) v.values.forEach(walk);
    }

    walk(jsonDecode(rec('c', '100').reportJson));
  });
}

/// تثبيتات أوسع للعدّاد من نموذجه الموثّق (مسافة بعد ':' و',' وسلاسل UTF-8 وأعداد صحيحة حرفية)، محسوبة يدويًّا.
/// هذه ليست قياسات Postgres جديدة ولا تُرفع سقوف بناءً عليها؛ قياس dev الحقيقي الوحيد في pgRenderParityTests،
/// والمطابقة النهائية مع Postgres المولَّد تبقى بوابة إثبات حيّة (لا تُختلق مخرجاته).
void pgRenderModelTests() {
  test('حاويات فارغة ومتداخلة وعميقة: عدّ حرفي بلا فواصل زائدة (نموذج العدّاد)', () {
    const fixed = <String, int>{
      '{}': 2,
      '[]': 2,
      '[[]]': 4,
      '[[[1]]]': 7,
      '{"a":{}}': 9,
      '{"a":[],"b":{}}': 18,
    };
    fixed.forEach((doc, len) => expect(pgJsonbRenderedBytes(doc), len, reason: doc));
    // تعشيش عميق بلا فواصل: المُعاد تنسيقه = المضغوط بايتًا بايت
    final deep = '${'[' * 50}1${']' * 50}';
    expect(pgJsonbRenderedBytes(deep), 101);
    expect(pgJsonbRenderedBytes(deep), utf8.encode(deep).length);
  });

  test('سلاسل بمحارف مهربة ومتعددة البايتات تُعدّ بترميز UTF-8 لنص JSON (نموذج العدّاد)', () {
    expect(pgJsonbRenderedBytes(r'{"s":"\n\t\\"}'), 15);
    expect(pgJsonbRenderedBytes('{"s":"${'é' * 10}"}'), 2 + 3 + 2 + 22);
  });

  test('حدود الأعداد الصحيحة: المليون مقبول وما فوقه مرفوض (نموذج العدّاد)', () {
    expect(pgJsonbRenderedBytes('{"x":1000000}'), 14);
    expect(pgJsonbRenderedBytes('{"x":-1000000}'), 15);
    expect(() => pgJsonbRenderedBytes('{"x":1000001}'), throwsFormatException);
    expect(() => pgJsonbRenderedBytes('{"x":-1000001}'), throwsFormatException);
  });

  test('قيد التمدد النظري ≤ 1.5× على عائلات النصوص والقيم الصغيرة المسموحة (نموذج، لا قياس Postgres)', () {
    // أسوأ حالة معروفة: عنصر '0' = بايت مضغوط و'0, ' = 3 بايتات معاد تنسيقها لكل فاصل (نسبة 1.5 على الفواصل).
    // لا أعداد عشرية/أُسّية هنا (مرفوضة أصلًا)؛ القيد نظري من بنية النموذج ولا يثبت سلوك الخادم.
    for (final n in [1, 3, 100, 5000]) {
      for (final doc in [
        jsonEncode(List.filled(n, 0)),
        jsonEncode(List.filled(n, '')),
        jsonEncode(List.filled(n, [null, true, false])),
        jsonEncode({'k': List.filled(n, 'é漢')}),
      ]) {
        final compact = utf8.encode(doc).length;
        final rendered = pgJsonbRenderedBytes(doc);
        expect(rendered, greaterThanOrEqualTo(compact), reason: 'لا انكماش بلا إعادة تنسيق أعداد');
        expect(rendered, lessThanOrEqualTo((1.5 * compact).ceil() + 8), reason: 'تمدد ≤ 1.5× (نموذج)');
      }
    }
  });
}

/// أطوال مقاسة على Postgres الحقيقي (dev، octet_length(jsonb::text)، 2026-11-25) مقابل عدّاد العميل لنفس النصوص.
void pgRenderParityTests() {
  const pg = <String, int>{
    r'{"a":1,"b":[1,2,3],"c":"x\"y\\z"}': 40,
    '{"k":"é漢😀"}': 18,
    r'{"k":"\u0001\n\t"}': 19,
    '[0,0,0]': 9,
    '[[],{},[[]]]': 14,
    '{"b":true,"n":null,"z":false}': 34,
    r'{"a":{"b":{"c":[1,{"d":"e"}]}}}': 36,
    r'{"s":"a/b\u00e9\u2028"}': 17,
  };
  test('عدّاد العميل يطابق Postgres الحقيقي على عينات نصوص وبنى (قياس dev)', () {
    pg.forEach((doc, len) => expect(pgJsonbRenderedBytes(doc), len, reason: doc));
  });
  test('أرقام: Postgres يحافظ على الأصفار اللاحقة ويوسّع الأُس، لذلك العميل يرفضها بدل أن يعدّها', () {
    // قياس dev: {"x":1.50}→11، {"x":1.0}→10 (المضغوط 10 و9)، {"x":1e30}→38، {"x":12345678901234567890}→27.
    for (final d in ['{"x":1.50}', '{"x":1.0}', '{"x":1e30}', '{"x":12345678901234567890}']) {
      expect(() => pgJsonbRenderedBytes(d), throwsFormatException, reason: d);
    }
  });
}
