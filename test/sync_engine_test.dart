import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/engines/alert_engine.dart';

/// خادم وهمي يحاكي سوبا بيز: أعداد numeric(18,6) بأصفار، أزمنة +00:00، مشغّل تحديث
/// يضع updated_at بساعة الخادم، سجلات الزكاة والمبيعات بلا تحديث.
class FakeRemote implements RemoteStore {
  final Map<String, Map<String, Map<String, Object?>>> data = {
    for (final t in ['bags', 'goals', 'alerts', 'sales', 'zakat_records']) t: {},
  };
  DateTime clock = DateTime.utc(2026, 11, 22, 12);
  bool failList = false;
  bool failWrites = false;
  int upserts = 0;
  int deletes = 0;

  DateTime tick() => clock = clock.add(const Duration(minutes: 1));

  static String _t(DateTime d) => '${d.toIso8601String().replaceFirst('Z', '')}+00:00';

  @override
  Future<List<Map<String, Object?>>> list(String table) async {
    if (failList) throw Exception('offline');
    return data[table]!.values.map((e) => Map<String, Object?>.of(e)).toList();
  }

  @override
  Future<Map<String, Object?>> upsert(String table, Map<String, Object?> row) async {
    if (failWrites) throw Exception('offline');
    upserts++;
    final id = row['id'] as String;
    final stored = Map<String, Object?>.of(row);
    for (final e in row.entries) {
      if (e.value is String && RegExp(r'^\d+(\.\d+)?$').hasMatch(e.value as String) && e.key != 'id') {
        if (const {'weight_grams', 'paid_egp_per_gram', 'making_paid_egp', 'target_grams', 'threshold_egp', 'change_pct'}
            .contains(e.key)) {
          stored[e.key] = Decimal.parse(e.value as String).toStringAsFixed(6);
        }
      }
    }
    stored['updated_at'] = _t(tick()); // مشغّل الخادم يضع الوقت عند كل كتابة
    if (!data[table]!.containsKey(id)) stored['updated_at'] = _t(tick());
    data[table]![id] = stored;
    return Map.of(stored);
  }

  @override
  Future<void> insertOnly(String table, Map<String, Object?> row) async {
    if (failWrites) throw Exception('offline');
    data[table]!.putIfAbsent(row['id'] as String, () => Map.of(row));
  }

  @override
  Future<void> delete(String table, String id) async {
    if (failWrites) throw Exception('offline');
    deletes++;
    data[table]!.remove(id);
  }
}

Bag bag(String id, String grams, {String note = ''}) => Bag(
      id: id,
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse(grams),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.parse('500'),
      boughtAt: DateTime.utc(2026, 10, 1),
      note: note,
    );

void main() {
  const alice = 'u:alice';
  const bob = 'u:bob';
  late PortfolioDb db;
  late FakeRemote remote;

  SyncEngine engine([String owner = alice]) => SyncEngine(db: db.connection, ownerId: owner, remote: remote);

  setUp(() {
    db = PortfolioDb.openAt(':memory:', ownerId: alice);
    AlertsDb.sharingConnection(db.connection, ownerId: alice);
    remote = FakeRemote();
  });
  tearDown(() => db.close());

  /// تعديل محلي بطابع زمني صريح لتفادي الاعتماد على دقة الميلي ثانية.
  void touch(String table, String id, String at) =>
      db.connection.execute('UPDATE $table SET updated_at = ? WHERE id = ?', [at, id]);

  test('الضيف مرفوض', () {
    expect(() => SyncEngine(db: db.connection, ownerId: 'local', remote: remote), throwsArgumentError);
  });

  test('دفع صف جديد ثم لا شيء يُدفع في المرة الثانية', () async {
    db.upsert(bag('b1', '10.5'));
    final r1 = await engine().sync();
    expect(r1.ok, isTrue);
    expect(r1.pushed, 1);
    expect(remote.data['bags']!['b1']!['weight_grams'], '10.500000');
    final up = remote.upserts;
    final r2 = await engine().sync();
    expect(r2.pushed, 0);
    expect(r2.pulledNew + r2.pulledUpdated + r2.deletedLocal + r2.deletedRemote, 0);
    expect(remote.upserts, up);
  });

  test('تعديل محلي أثناء الانقطاع يُدفع لاحقًا وفشل الدفع لا يضيعه', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.upsert(bag('b1', '12', note: 'عدّلت'));
    touch('bags', 'b1', '2030-01-01T00:00:00.000Z');
    remote.failWrites = true;
    final bad = await engine().sync();
    expect(bad.ok, isFalse);
    expect(remote.data['bags']!['b1']!['weight_grams'], '10.000000');
    remote.failWrites = false;
    final good = await engine().sync();
    expect(good.ok, isTrue);
    expect(remote.data['bags']!['b1']!['weight_grams'], '12.000000');
    expect(db.loadAll().single.weightGrams, Decimal.parse('12'));
  });

  test('سحب صف جديد وتعديل بعيد، بلا رفع للتوقيت المحلي', () async {
    remote.data['goals']!['g9'] = {
      'id': 'g9',
      'metal': 'GOLD',
      'target_grams': '100.000000',
      'name': 'من جهاز آخر',
      'created_at': '2026-11-20T10:00:00+00:00',
      'updated_at': '2026-11-20T10:00:00+00:00',
    };
    final r = await engine().sync();
    expect(r.pulledNew, 1);
    final g = db.loadGoals().single;
    expect(g.name, 'من جهاز آخر');
    expect(g.targetGrams, Decimal.parse('100'));
    // تعديل بعيد
    remote.data['goals']!['g9'] = {...remote.data['goals']!['g9']!, 'name': 'جديد', 'updated_at': '2026-11-21T10:00:00+00:00'};
    final r2 = await engine().sync();
    expect(r2.pulledUpdated, 1);
    expect(r2.pushed, 0);
    expect(db.loadGoals().single.name, 'جديد');
  });

  test('تعارض تعديل مزدوج: الأحدث يفوز في الاتجاهين', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    // بعيد أحدث
    remote.data['bags']!['b1'] = {...remote.data['bags']!['b1']!, 'weight_grams': '20.000000', 'updated_at': '2027-01-01T00:00:00+00:00'};
    db.upsert(bag('b1', '15'));
    touch('bags', 'b1', '2026-12-01T00:00:00.000Z');
    final r = await engine().sync();
    expect(r.conflicts, 1);
    expect(db.loadAll().single.weightGrams, Decimal.parse('20'));
    // محلي أحدث
    remote.data['bags']!['b1'] = {...remote.data['bags']!['b1']!, 'weight_grams': '30.000000', 'updated_at': '2027-02-01T00:00:00+00:00'};
    db.upsert(bag('b1', '25'));
    touch('bags', 'b1', '2027-03-01T00:00:00.000Z');
    final r2 = await engine().sync();
    expect(r2.conflicts, 1);
    expect(remote.data['bags']!['b1']!['weight_grams'], '25.000000');
  });

  test('حذف محلي يُدفع، ويبقى معلّقًا عند الانقطاع ويُكمل لاحقًا', () async {
    db.upsert(bag('b1', '10'));
    db.upsert(bag('b2', '5'));
    await engine().sync();
    expect(db.remove('b1'), isTrue);
    remote.failWrites = true;
    final bad = await engine().sync();
    expect(bad.ok, isFalse);
    expect(remote.data['bags']!.containsKey('b1'), isTrue);
    expect(db.loadAll().map((b) => b.id), ['b2']); // لم يعد من الخادم
    remote.failWrites = false;
    final good = await engine().sync();
    expect(good.deletedRemote, 1);
    expect(remote.data['bags']!.keys, ['b2']);
    expect(db.loadAll().map((b) => b.id), ['b2']);
  });

  test('حذف محلي مقابل تعديل بعيد أحدث: التعديل يبقى ويعود', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.remove('b1');
    remote.data['bags']!['b1'] = {...remote.data['bags']!['b1']!, 'note': 'عدّلته من جهاز آخر', 'updated_at': '2099-01-01T00:00:00+00:00'};
    final r = await engine().sync();
    expect(r.conflicts, 1);
    expect(remote.data['bags']!.containsKey('b1'), isTrue);
    expect(db.loadAll().single.note, 'عدّلته من جهاز آخر');
  });

  test('حذف بعيد يُحذف محليًّا، إلا إن عُدّل محليًّا فيبقى ويُرفع', () async {
    db.upsert(bag('b1', '10'));
    db.upsert(bag('b2', '5'));
    await engine().sync();
    remote.data['bags']!.remove('b1');
    remote.data['bags']!.remove('b2');
    db.upsert(bag('b2', '6'));
    touch('bags', 'b2', '2035-01-01T00:00:00.000Z');
    final r = await engine().sync();
    expect(r.deletedLocal, 1);
    expect(db.loadAll().map((b) => b.id), ['b2']);
    expect(remote.data['bags']!.containsKey('b2'), isTrue);
    expect(remote.data['bags']!['b2']!['weight_grams'], '6.000000');
    // الحذف المسحوب من الخادم لا يتحول إلى حذف محلي معلّق يُدفع ثانية.
    expect(db.connection.select('SELECT * FROM sync_tombstones').length, 0);
    final r2 = await engine().sync();
    expect(r2.deletedRemote, 0);
    expect(r2.ok, isTrue);
  });

  test('فشل الجلب لا يغيّر شيئًا محليًّا ولا بعيدًا', () async {
    db.upsert(bag('b1', '10'));
    remote.failList = true;
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(remote.data['bags'], isEmpty);
    expect(db.loadAll().length, 1);
  });

  test('سجل الزكاة: يُدفع مرة، لا يُعدَّل أبدًا، حذفه يُدفع', () async {
    final rec = ZakatRecord(
      id: 'zr_1',
      savedAt: DateTime.utc(2026, 11, 22, 10),
      dueText: '1000',
      reached: true,
      reportJson: jsonEncode({'v': 1, 'm': 2, 'x': 'أصل'}),
    );
    db.insertZakatRecord(rec);
    await engine().sync();
    expect((remote.data['zakat_records']!['zr_1']!['report_json'] as Map)['x'], 'أصل');
    // لو تغيّر البعيد لا يُكتب فوق المحلي
    (remote.data['zakat_records']!['zr_1']!['report_json'] as Map)['x'] = 'تلاعب';
    await engine().sync();
    expect(jsonDecode(db.loadZakatRecords().single.reportJson)['x'], 'أصل');
    // سحب سجل من جهاز آخر
    remote.data['zakat_records']!['zr_2'] = {
      'id': 'zr_2',
      'saved_at': '2026-11-21T10:00:00+00:00',
      'due_text': '500',
      'reached': false,
      'report_json': {'v': 1},
    };
    final r = await engine().sync();
    expect(r.pulledNew, 1);
    expect(db.loadZakatRecords().length, 2);
    expect(db.removeZakatRecord('zr_1'), isTrue);
    await engine().sync();
    expect(remote.data['zakat_records']!.containsKey('zr_1'), isFalse);
  });

  test('مبيعات: تُدفع كلقطة، والبيع الذي يزيل الكيس يرسل حذف الكيس أيضًا', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.connection.execute(
      "INSERT INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at) "
      "VALUES ('s1', ?, 'b1', 'GOLD_21', '10', '40000', '0', '35000', '5000', '2026-11-22T00:00:00.000Z')",
      [alice],
    );
    db.remove('b1');
    final r = await engine().sync();
    expect(r.ok, isTrue);
    expect(remote.data['sales']!.containsKey('s1'), isTrue);
    expect(remote.data['bags']!.containsKey('b1'), isFalse);
  });

  test('عزل الحسابات: حسابان على الجهاز لا يختلطان ولا يسحب أحدهما بيانات الآخر', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    // حساب بوب على نفس الجهاز، بخادمه هو
    final bobDb = PortfolioDb.openAt(':memory:', ownerId: bob);
    final bobRemote = FakeRemote();
    AlertsDb.sharingConnection(bobDb.connection, ownerId: bob);
    bobDb.upsert(bag('b2', '3'));
    await SyncEngine(db: bobDb.connection, ownerId: bob, remote: bobRemote).sync();
    expect(bobRemote.data['bags']!.keys, ['b2']);
    expect(remote.data['bags']!.keys, ['b1']);
    bobDb.close();
  });

  test('عزل على نفس القاعدة: مزامنة أليس لا تلمس صفوف بوب ولا تدفعها', () async {
    db.upsert(bag('b1', '10'));
    db.connection.execute(
      "INSERT INTO bags (id, owner_id, asset_code, weight_grams, paid_egp_per_gram, making_paid_egp, bought_at, note) "
      "VALUES ('bob-b', ?, 'GOLD_21', '3', '3000', '0', '2026-10-01T00:00:00.000Z', '')",
      [bob],
    );
    await engine().sync();
    expect(remote.data['bags']!.keys, ['b1']);
    // خادم أليس لا يحذف صف بوب المحلي حين يغيب عنه
    expect(db.connection.select("SELECT id FROM bags WHERE owner_id = ?", [bob]).length, 1);
    // معرف بعيد يطابق صف مالك محلي آخر: لا يُكتب فوقه ويُبلَّغ فشلًا
    remote.data['bags']!['bob-b'] = {
      'id': 'bob-b', 'asset_code': 'GOLD_21', 'weight_grams': '99.000000', 'paid_egp_per_gram': '1.000000',
      'making_paid_egp': '0.000000', 'bought_at': '2026-10-01T00:00:00+00:00', 'note': '',
      'created_at': '2026-10-01T00:00:00+00:00', 'updated_at': '2026-10-01T00:00:00+00:00',
    };
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(db.connection.select("SELECT weight_grams FROM bags WHERE id = 'bob-b'").first['weight_grams'], '3');
  });

  test('استعادة نسخة (حذف الكل ثم إعادة الإدراج) لا تحذف الصفوف المستعادة بعيدًا', () async {
    db.upsert(bag('b1', '10'));
    db.upsert(bag('b2', '5'));
    await engine().sync();
    db.transaction(() {
      db.connection.execute('DELETE FROM bags WHERE owner_id = ?', [alice]);
      db.upsert(bag('b1', '10'));
    });
    final r = await engine().sync();
    expect(r.deletedRemote, 1); // b2 غائب من النسخة: حذف بعيد صحيح
    expect(remote.data['bags']!.keys, ['b1']);
    expect(db.loadAll().map((b) => b.id), ['b1']);
  });

  test('حذف تنبيه بعيد لا يحذف أحداثه المحلية الأخرى، وسحب تنبيه محدّث لا يحذف أحداثه', () async {
    final alerts = AlertsDb.sharingConnection(db.connection, ownerId: alice);
    alerts.upsertRule(AlertRule(
      id: 'a1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('5000'),
    ));
    db.connection.execute(
        "INSERT INTO alert_events (id, owner_id, alert_id, price_egp, fired_at) VALUES ('e1', ?, 'a1', '5100', '2026-11-22T00:00:00Z')",
        [alice]);
    await engine().sync();
    remote.data['alerts']!['a1'] = {...remote.data['alerts']!['a1']!, 'cooldown_min': 1440, 'updated_at': '2099-01-01T00:00:00+00:00'};
    await engine().sync();
    expect(db.connection.select("SELECT cooldown_min FROM alerts WHERE id='a1'").first['cooldown_min'], 1440);
    expect(db.connection.select('SELECT id FROM alert_events').length, 1);
  });
}
