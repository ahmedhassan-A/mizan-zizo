import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/engines/alert_engine.dart';

import 'support/fake_remote.dart';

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


  int count(String sql) => db.connection.select(sql).first.values.first as int;
  int conflictRows() => count('SELECT COUNT(*) FROM sync_conflicts');

  void sale(String id, String bagId, String grams) => db.connection.execute(
        "INSERT INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at) "
        "VALUES (?, ?, ?, 'GOLD_21', ?, '40000', '0', '35000', '5000', '2026-11-22T00:00:00.000Z')",
        [id, alice, bagId, grams],
      );

  test('الضيف مرفوض', () {
    expect(() => SyncEngine(db: db.connection, ownerId: 'local', remote: remote), throwsArgumentError);
  });

  test('دفع صف جديد ثم لا شيء يُدفع في المرة الثانية', () async {
    db.upsert(bag('b1', '10.5'));
    final r1 = await engine().sync();
    expect(r1.ok, isTrue);
    expect(r1.pushed, 1);
    expect(remote.data['bags']!['b1']!['weight_grams'], '10.500000');
    final n = remote.pushes;
    final r2 = await engine().sync();
    expect(r2.pushed + r2.pulledNew + r2.pulledUpdated + r2.deletedLocal + r2.deletedRemote, 0);
    expect(remote.pushes, n);
  });

  test('تعديل محلي أثناء الانقطاع يبقى معلّقًا ويُدفع لاحقًا', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.upsert(bag('b1', '12', note: 'عدّلت'));
    remote.failPush = true;
    expect((await engine().sync()).ok, isFalse);
    expect(remote.data['bags']!['b1']!['weight_grams'], '10.000000');
    remote.failPush = false;
    expect((await engine().sync()).ok, isTrue);
    expect(remote.data['bags']!['b1']!['weight_grams'], '12.000000');
  });

  test('سحب صف جديد وتعديل بعيد بلا رفع', () async {
    remote.data['goals']!['g9'] = {
      'id': 'g9', 'metal': 'GOLD', 'target_grams': '100.000000', 'name': 'من جهاز آخر',
      'created_at': '2026-11-20T10:00:00+00:00', 'updated_at': '2026-11-20T10:00:00+00:00', 'rev': 5,
    };
    final r = await engine().sync();
    expect(r.pulledNew, 1);
    expect(db.loadGoals().single.targetGrams, Decimal.parse('100'));
    remote.serverEdit('goals', 'g9', {'name': 'جديد'});
    final r2 = await engine().sync();
    expect(r2.pulledUpdated, 1);
    expect(r2.pushed, 0);
    expect(db.loadGoals().single.name, 'جديد');
  });

  test('تعارض تعديل مزدوج: الخادم يفوز مهما كانت الساعة المحلية، والخاسر محفوظ', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    remote.serverEdit('bags', 'b1', {'weight_grams': '20'});
    db.upsert(bag('b1', '15'));
    db.connection.execute("UPDATE bags SET updated_at = '2099-01-01T00:00:00.000Z' WHERE id = 'b1'"); // ساعة جهاز متقدمة
    final r = await engine().sync();
    expect(r.conflicts, 1);
    expect(db.loadAll().single.weightGrams, Decimal.parse('20'));
    expect(remote.data['bags']!['b1']!['weight_grams'], '20.000000');
    final c = db.connection.select('SELECT * FROM sync_conflicts').single;
    expect(c['kind'], 'both-edited');
    expect(jsonDecode(c['local_json'] as String)['weight_grams'], '15');
    expect(SyncEngine.unseenConflicts(db.connection, alice), 1);
    // ساعة جهاز متأخرة لا تجعل التعديل المحلي يضيع إن لم يتغير الخادم
    db.upsert(bag('b1', '22'));
    db.connection.execute("UPDATE bags SET updated_at = '2001-01-01T00:00:00.000Z' WHERE id = 'b1'");
    await engine().sync();
    expect(remote.data['bags']!['b1']!['weight_grams'], '22.000000');
  });

  test('حذف محلي يُدفع، ويبقى معلّقًا عند الانقطاع ويُكمل لاحقًا', () async {
    db.upsert(bag('b1', '10'));
    db.upsert(bag('b2', '5'));
    await engine().sync();
    expect(db.remove('b1'), isTrue);
    remote.failPush = true;
    expect((await engine().sync()).ok, isFalse);
    expect(remote.data['bags']!.containsKey('b1'), isTrue);
    expect(db.loadAll().map((b) => b.id), ['b2']);
    remote.failPush = false;
    final good = await engine().sync();
    expect(good.deletedRemote, 1);
    expect(remote.data['bags']!.keys, ['b2']);
    expect(remote.tombs['bags']!.containsKey('b1'), isTrue);
  });

  test('حذف محلي مقابل تعديل بعيد: التعديل يعود والحذف المفقود محفوظ', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.remove('b1');
    remote.serverEdit('bags', 'b1', {'note': 'عدّلته من جهاز آخر'});
    final r = await engine().sync();
    expect(r.conflicts, 1);
    expect(db.loadAll().single.note, 'عدّلته من جهاز آخر');
    expect(count("SELECT COUNT(*) FROM sync_conflicts WHERE kind = 'deleted-here-edited-there'"), 1);
  });

  test('شاهد حذف بعيد يحذف محليًّا؛ وإن كان معدّلًا محليًّا يُحفظ التعديل في التعارضات', () async {
    db.upsert(bag('b1', '10'));
    db.upsert(bag('b2', '5'));
    await engine().sync();
    remote.serverDelete('bags', 'b1');
    remote.serverDelete('bags', 'b2');
    db.upsert(bag('b2', '6'));
    final r = await engine().sync();
    expect(r.deletedLocal, 2);
    expect(db.loadAll(), isEmpty);
    expect(conflictRows(), 1); // تعديل b2 المحلي
    expect(count('SELECT COUNT(*) FROM sync_tombstones'), 0);
    expect((await engine().sync()).deletedRemote, 0);
  });

  test('غياب صف بلا شاهد حذف ليس حذفًا: لا يُحذف محليًّا ويُعاد رفعه', () async {
    db.upsert(bag('b1', '10'));
    db.upsert(bag('b2', '5'));
    await engine().sync();
    remote.data['bags']!.remove('b1'); // اختفاء بلا شاهد (خطأ فلترة/جلب ناقص/فقد)
    final r = await engine().sync();
    expect(r.deletedLocal, 0);
    expect(db.loadAll().length, 2);
    expect(remote.data['bags']!.containsKey('b1'), isTrue);
  });

  test('لقطة ناقصة أو جلب فاشل لا يغيّران شيئًا', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    remote.snapshotIncomplete = true;
    remote.hideIds = {'b1'};
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(db.loadAll().length, 1);
    remote.snapshotIncomplete = false;
    remote.hideIds = {};
    remote.failPull = true;
    expect((await engine().sync()).ok, isFalse);
    expect(db.loadAll().length, 1);
    expect(remote.data['bags']!.length, 1);
  });

  test('جهاز قديم بعد حذف بعيد: لا يبعث المحذوف حيًّا ولا يحذف الأحدث', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    remote.serverDelete('bags', 'b1');
    // الجهاز لم يعدّل شيئًا: السحب يحذف محليًّا فقط
    expect((await engine().sync()).deletedLocal, 1);
    expect(remote.data['bags'], isEmpty);
    expect(remote.tombs['bags']!.containsKey('b1'), isTrue);
  });

  test('أول مزامنة: نفس المحتوى يُربط بلا تكرار، وإن اختلف يفوز الخادم ويُحفظ المحلي', () async {
    db.upsert(bag('b1', '10'));
    db.upsert(bag('b2', '5'));
    remote.data['bags']!['b1'] = {
      'id': 'b1', 'asset_code': 'GOLD_21', 'weight_grams': '10.000000', 'paid_egp_per_gram': '3000.000000',
      'making_paid_egp': '500.000000', 'bought_at': '2026-10-01T00:00:00+00:00', 'note': '',
      'created_at': '2026-10-01T00:00:00+00:00', 'updated_at': '2026-10-01T00:00:00+00:00', 'rev': 7,
    };
    remote.data['bags']!['b2'] = {...remote.data['bags']!['b1']!, 'id': 'b2', 'weight_grams': '99.000000', 'rev': 8};
    final r = await engine().sync();
    expect(r.ok, isTrue);
    expect(r.conflicts, 1);
    expect(db.loadAll().firstWhere((b) => b.id == 'b1').weightGrams, Decimal.parse('10'));
    expect(db.loadAll().firstWhere((b) => b.id == 'b2').weightGrams, Decimal.parse('99'));
    expect(conflictRows(), 1);
  });

  test('بيع وتعديل كيسه يُدفعان في حزمة واحدة ذرّية', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.upsert(bag('b1', '4'));
    sale('s1', 'b1', '6');
    final n = remote.pushes;
    final r = await engine().sync();
    expect(r.ok, isTrue);
    expect(remote.pushes, n + 1);
    expect(remote.data['sales']!.containsKey('s1'), isTrue);
    expect(remote.data['bags']!['b1']!['weight_grams'], '4.000000');
  });

  test('رفع ثبت وضاع ردّه: المزامنة التالية تتعرف عليه بلا تكرار ولا عدّ مزدوج', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.upsert(bag('b1', '4'));
    sale('s1', 'b1', '6');
    remote.dropResponseAfterCommit = true;
    expect((await engine().sync()).ok, isFalse);
    remote.dropResponseAfterCommit = false;
    expect(remote.data['sales']!.length, 1);
    final r = await engine().sync();
    expect(r.ok, isTrue);
    expect(r.conflicts, 0);
    expect(remote.data['sales']!.length, 1);
    expect(remote.data['bags']!['b1']!['weight_grams'], '4.000000');
    expect(db.loadAll().single.weightGrams, Decimal.parse('4'));
    expect(count('SELECT COUNT(*) FROM sales'), 1);
  });

  test('بيع محلي على كيس عدّله جهاز آخر: الخادم يفوز ويُتراجع عن البيع ويُحفظ (لا عدّ مزدوج)', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    remote.serverEdit('bags', 'b1', {'weight_grams': '9'});
    db.upsert(bag('b1', '4'));
    sale('s1', 'b1', '6');
    final r = await engine().sync();
    expect(r.ok, isTrue);
    expect(remote.data['sales'], isEmpty);
    expect(count('SELECT COUNT(*) FROM sales'), 0);
    expect(db.loadAll().single.weightGrams, Decimal.parse('9'));
    expect(count("SELECT COUNT(*) FROM sync_conflicts WHERE kind = 'sale-rolled-back'"), 1);
  });

  test('تعارض أثناء الدفع (تغيّر الخادم بين الجلب والدفع) لا يطبّق شيئًا ثم يُحسم في المحاولة التالية', () async {
    db.upsert(bag('b1', '10'));
    await engine().sync();
    db.upsert(bag('b1', '4'));
    sale('s1', 'b1', '6');
    final real = remote;
    final racing = _RacingRemote(real, () => real.serverEdit('bags', 'b1', {'note': 'سباق'}));
    final r = await SyncEngine(db: db.connection, ownerId: alice, remote: racing).sync();
    expect(r.ok, isTrue);
    expect(real.data['sales'], isEmpty); // الحزمة الأولى لم تُطبَّق نصفها
    expect(db.loadAll().single.weightGrams, Decimal.parse('10'));
    expect(count('SELECT COUNT(*) FROM sales'), 0);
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
      'rev': 4,
    };
    final r = await engine().sync();
    expect(r.pulledNew, 1);
    expect(db.loadZakatRecords().length, 2);
    expect(db.removeZakatRecord('zr_1'), isTrue);
    await engine().sync();
    expect(remote.data['zakat_records']!.containsKey('zr_1'), isFalse);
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
      'created_at': '2026-10-01T00:00:00+00:00', 'updated_at': '2026-10-01T00:00:00+00:00',  'rev': 3,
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
    remote.serverEdit('alerts', 'a1', {'cooldown_min': 1440});
    await engine().sync();
    expect(db.connection.select("SELECT cooldown_min FROM alerts WHERE id='a1'").first['cooldown_min'], 1440);
    expect(db.connection.select('SELECT id FROM alert_events').length, 1);
  });
}

/// يحاكي سباقًا: أول دفع يسبقه تعديل من جهاز آخر في الخادم.
class _RacingRemote implements RemoteStore {
  _RacingRemote(this.inner, this.race);
  final FakeRemote inner;
  final void Function() race;
  bool fired = false;
  @override
  Future<RemoteSnapshot> pull() => inner.pull();
  @override
  Future<PushResult> push(List<PushOp> ops) {
    if (!fired) {
      fired = true;
      race();
    }
    return inner.push(ops);
  }
}
