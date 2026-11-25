import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:mizan/src/data/sync_providers.dart';

import 'support/fake_remote.dart';

Bag bag(String id, String grams) => Bag(
      id: id,
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse(grams),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.parse('500'),
      boughtAt: DateTime.utc(2026, 10, 1),
      note: '',
    );

void main() {
  const alice = 'u:alice';
  late PortfolioDb db;
  late FakeRemote remote;
  SyncEngine engine({int chunk = kMaxChangesPerPush}) =>
      SyncEngine(db: db.connection, ownerId: alice, remote: remote, pushChunkSize: chunk);

  setUp(() {
    db = PortfolioDb.openAt(':memory:', ownerId: alice);
    AlertsDb.sharingConnection(db.connection, ownerId: alice);
    remote = FakeRemote();
  });
  tearDown(() => db.close());

  void sale(String id, String bagId, String grams) => db.connection.execute(
        "INSERT INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at) "
        "VALUES (?, ?, ?, 'GOLD_21', ?, '40000', '0', '35000', '5000', '2026-11-22T00:00:00.000Z')",
        [id, alice, bagId, grams],
      );

  test('501 pending bags: three pushes of at most 200, everything lands, second sync is a no-op', () async {
    for (var i = 0; i < 501; i++) {
      db.upsert(bag('b$i', '1'));
    }
    final r = await engine().sync();
    expect(r.ok, isTrue, reason: '${r.failures}');
    expect(remote.pushLog.map((c) => c.length).toList(), [200, 200, 101]);
    expect(remote.data['bags']!.length, 501);
    final n = remote.pushes;
    await engine().sync();
    expect(remote.pushes, n, reason: 'nothing left to push');
  });

  test('1500 pending bags: eight pushes, all converge', () async {
    for (var i = 0; i < 1500; i++) {
      db.upsert(bag('b$i', '1'));
    }
    final r = await engine().sync();
    expect(r.ok, isTrue, reason: '${r.failures}');
    expect(remote.pushLog.length, 8);
    expect(remote.data['bags']!.length, 1500);
  });

  test('a sale and its bag edit never split across chunks', () async {
    for (var i = 0; i < 6; i++) {
      db.upsert(bag('b$i', '10'));
    }
    await engine().sync();
    remote.pushLog.clear();
    for (var i = 0; i < 6; i++) {
      db.upsert(bag('b$i', '4'));
      sale('s$i', 'b$i', '6');
    }
    final r = await engine(chunk: 3).sync();
    expect(r.ok, isTrue, reason: '${r.failures}');
    for (final chunk in remote.pushLog) {
      final bags = {for (final o in chunk.where((o) => o.table == 'bags')) o.id};
      final sales = [for (final o in chunk.where((o) => o.table == 'sales')) o.row!['bag_id']];
      for (final b in sales) {
        expect(bags.contains(b), isTrue, reason: 'sale for $b must travel with its bag edit');
      }
    }
    expect(remote.data['sales']!.length, 6);
    expect(remote.data['bags']!['b3']!['weight_grams'], '4.000000');
  });

  test('failure in the second chunk: first chunk stays committed, retry finishes without duplicates', () async {
    for (var i = 0; i < 6; i++) {
      db.upsert(bag('b$i', '1'));
    }
    remote.throwOnPush = 2;
    final r1 = await engine(chunk: 3).sync();
    expect(r1.ok, isFalse);
    expect(remote.data['bags']!.length, 3);
    remote.throwOnPush = null;
    final r2 = await engine(chunk: 3).sync();
    expect(r2.ok, isTrue, reason: '${r2.failures}');
    expect(remote.data['bags']!.length, 6);
    final rows = db.connection.select('SELECT COUNT(*) AS n FROM bags').first['n'];
    expect(rows, 6);
  });

  test('one atomic unit above the hard cap is quarantined; unrelated changes still sync', () async {
    db.upsert(bag('b1', '1000'));
    await engine().sync();
    final b1State = db.connection.select("SELECT content FROM sync_state WHERE tbl='bags' AND row_id='b1'").first['content'];
    remote.pushLog.clear();
    for (var i = 0; i < 501; i++) {
      sale('s$i', 'b1', '1');
    }
    db.upsert(bag('b1', '400'));
    db.upsert(bag('other', '5'));
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(r.quarantined, ['قطعة ومبيعاتها (b1…)']);
    expect(remote.data['bags']!.containsKey('other'), isTrue, reason: 'unrelated bag synced');
    expect(remote.data['sales']!.isEmpty, isTrue);
    final all = remote.pushLog.expand((c) => c).toList();
    expect(all.any((o) => o.id == 'b1'), isFalse);
    expect(all.any((o) => o.table == 'sales'), isFalse);
    // العزل لا يحذف محليًّا: القطعة بتعديلها وكل مبيعاتها تبقى محلية ومعلّقة
    expect(db.connection.select("SELECT weight_grams FROM bags WHERE id='b1'").first['weight_grams'].toString(), startsWith('400'));
    expect(db.connection.select('SELECT COUNT(*) AS n FROM sales').first['n'], 501);
    // الوحدة المعزولة تبقى معلّقة وتُذكر من جديد، ولا تلوّث ما بعدها
    final r2 = await engine().sync();
    expect(r2.quarantined, ['قطعة ومبيعاتها (b1…)']);
    // الحالة المربوطة ما زالت بالقيمة القديمة (التعديل معلّق لا مُعلَّم كمزامَن)، والمبيعات الجديدة بلا ربط أصلًا
    final st = db.connection.select("SELECT content FROM sync_state WHERE tbl='bags' AND row_id='b1'");
    expect(st, hasLength(1), reason: 'العزل لا يحذف ربط المزامنة القديم');
    expect(st.first['content'], b1State, reason: 'المحتوى المربوط = ما قبل التعديل حرفيًّا = التعديل معلّق');
    expect(db.connection.select("SELECT COUNT(*) AS n FROM sync_state WHERE tbl='sales'").first['n'], 0, reason: 'مبيعات جديدة بلا ربط = تُعاد');
  });

  test('chunks respect exact wire bytes: twenty 60KB bags never exceed the byte budget', () async {
    for (var i = 0; i < 20; i++) {
      db.upsert(Bag(
          id: 'b$i',
          assetCode: 'GOLD_21',
          weightGrams: Decimal.parse('1'),
          paidEgpPerGram: Decimal.parse('3000'),
          makingPaidEgp: Decimal.parse('0'),
          boughtAt: DateTime.utc(2026, 10, 1),
          note: 'x' * 60000));
    }
    final r = await engine().sync();
    expect(r.ok, isTrue, reason: '${r.failures}');
    expect(remote.data['bags']!.length, 20);
    for (final c in remote.pushLog) {
      final bytes = c.fold<int>(0, (a, o) => a + o.wireBytes);
      expect(bytes, lessThanOrEqualTo(kMaxPushBytes));
    }
    expect(remote.pushLog.length, greaterThan(2));
  });

  test('a single change above 128KB is quarantined and does not block others', () async {
    db.upsert(Bag(
        id: 'huge',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('1'),
        paidEgpPerGram: Decimal.parse('3000'),
        makingPaidEgp: Decimal.parse('0'),
        boughtAt: DateTime.utc(2026, 10, 1),
        note: 'y' * 200000));
    db.upsert(bag('small', '2'));
    final r = await engine().sync();
    expect(r.quarantined, ['قطعة ومبيعاتها (huge…)']);
    expect(r.ok, isFalse);
    expect(remote.data['bags']!.keys, ['small']);
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='huge'"), isNotEmpty, reason: 'local data intact');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='huge'"), isEmpty, reason: 'new row without sync_state stays pending');
    final r2 = await engine().sync();
    expect(r2.quarantined, ['قطعة ومبيعاتها (huge…)'], reason: 'second sync re-plans and re-quarantines it');
  });

  test('chunk 1 succeeds, chunk 2 conflicts: chunk 1 is not re-pushed, retry converges', () async {
    for (var i = 0; i < 4; i++) {
      db.upsert(bag('b$i', '10'));
    }
    await engine(chunk: 2).sync();
    remote.pushLog.clear();
    for (var i = 0; i < 4; i++) {
      db.upsert(bag('b$i', '3'));
    }
    remote.serverEdit('bags', 'b3', {'note': 'من جهاز آخر'});
    final r = await engine(chunk: 2).sync();
    final pushedFirst = remote.pushLog.first.map((o) => o.id).toList();
    final later = remote.pushLog.skip(1).expand((c) => c).map((o) => o.id).toList();
    for (final id in pushedFirst) {
      expect(later.where((x) => x == id), isEmpty, reason: 'committed chunk $id not re-pushed');
    }
    final r2 = await engine(chunk: 2).sync();
    expect(r2.ok, isTrue, reason: '${r.failures} ${r2.failures}');
    expect(remote.data['bags']!.length, 4);
    expect(db.connection.select('SELECT count(*) c FROM bags').first['c'], 4);
  });

  test('server applied a chunk but the response was lost: retry reconciles, no duplicates', () async {
    for (var i = 0; i < 4; i++) {
      db.upsert(bag('b$i', '10'));
    }
    remote.dropResponseAfterCommit = true;
    final r1 = await engine(chunk: 2).sync();
    expect(r1.ok, isFalse);
    remote.dropResponseAfterCommit = false;
    final r2 = await engine(chunk: 2).sync();
    final r3 = await engine(chunk: 2).sync();
    expect(r3.ok, isTrue, reason: '${r2.failures} ${r3.failures}');
    expect(remote.data['bags']!.length, 4);
    expect(db.connection.select('SELECT count(*) c FROM bags').first['c'], 4);
  });

  test('server size-cap error is reported as a size problem, not as the alerts limit', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'sync_cap_changes: too many changes';
    final r = await engine().sync();
    expect(r.quarantined, hasLength(1), reason: 'رفض حجم لوحدة منفردة = عزل دائم');
    expect(r.failures, isEmpty);
    expect(r.ok, isFalse);
    final m = syncFailureMessage(r);
    expect(m, isNot(contains('sync_cap_')));
    expect(m, isNot(contains('التنبيهات')));
    expect(m, contains('مش هيتحل بإعادة المحاولة'));
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='b1'"), isNotEmpty, reason: 'local data intact');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='b1'"), isEmpty, reason: 'no sync_state = stays pending and re-planned');
  });

  test('bare 54000 without the alerts text is not mapped to the alerts guidance', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'PostgrestException code 54000 program limit';
    final r = await engine().sync();
    expect(r.failures.join(' '), isNot(contains('التنبيهات')));
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='b1'"), isNotEmpty, reason: 'fatal path keeps local data');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='b1'"), isEmpty, reason: 'no sync_state = stays pending');
  });

  test('real alerts cap text still maps to the alerts guidance', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'too many alerts';
    final r = await engine().sync();
    expect(r.failures.join(' '), contains('التنبيهات'));
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='b1'"), isNotEmpty, reason: 'fatal path keeps local data');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='b1'"), isEmpty, reason: 'no sync_state = stays pending');
  });

  test('الإبلاغ عن العنصر المعزول مرة واحدة حتى لو أُعيد التخطيط بعد تعارض، بلا طلب حذف', () async {
    db.upsert(bag('ok', '10'));
    await engine().sync();
    db.upsert(Bag(
        id: 'huge',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('1'),
        paidEgpPerGram: Decimal.parse('3000'),
        makingPaidEgp: Decimal.parse('0'),
        boughtAt: DateTime.utc(2026, 10, 1),
        note: 'y' * 100000));
    db.upsert(bag('ok', '3'));
    remote.serverEdit('bags', 'ok', {'note': 'من جهاز آخر'});
    final r = await engine().sync();
    expect(r.quarantined, hasLength(1));
    expect(r.failures.where((f) => f.contains('huge')), isEmpty, reason: 'بنية منفصلة لا نص عربي');
    expect(r.ok, isFalse);
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='huge'"), isNotEmpty, reason: 'المعزول باقٍ محليًّا');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='huge'"), isEmpty, reason: 'بلا ربط = معلّق');
  });

  test('خطأ قيد حجم تقرير الزكاة من الخادم (23514) يُعرض كمشكلة حجم لا كخطأ عام', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'new row for relation "zakat_records" violates check constraint "zakat_report_json_size"';
    final r = await engine().sync();
    expect(r.quarantined, hasLength(1));
    expect(syncFailureMessage(r), isNot(contains('zakat_report_json_size')));
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='b1'"), isNotEmpty, reason: 'المرفوض يبقى محليًّا');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='b1'"), isEmpty, reason: 'بلا ربط = معلّق ويُعاد');
  });

  test('الخادم يرفض حجم وحدة داخل جزء: تُقسَّم الوحدات وتُرفع الصالحة وتُعزل المرفوضة فقط، بلا نص خام', () async {
    for (final id in ['g1', 'bad', 'g2']) {
      db.upsert(bag(id, '1'));
    }
    remote.rejectSizeIf = (o) => o.id == 'bad';
    final r = await engine().sync();
    expect(remote.data['bags']!.keys.toSet(), {'g1', 'g2'});
    expect(r.quarantined, ['قطعة ومبيعاتها (bad…)']);
    expect(r.failures, isEmpty);
    expect(syncFailureMessage(r), isNot(contains('sync_cap_')));
    // المحلي سليم والمرفوضة تبقى معلّقة؛ مزامنة ثانية لا ترفع الصالحة ثانيةً ولا تُسقط شيئًا
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='bad'"), isNotEmpty);
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='bad'"), isEmpty, reason: 'بلا ربط = يُعاد تخطيطه');
    final n = remote.data['bags']!.length;
    final r2 = await engine().sync();
    expect(remote.data['bags']!.length, n);
    expect(r2.quarantined, hasLength(1));
  });

  test('رفض حجم لوحدة بيع+كيس مرتبطتين يعزل الوحدة كلها ولا يرفع نصفها', () async {
    db.upsert(bag('p1', '10'));
    await engine().sync();
    final p1State = db.connection.select("SELECT content FROM sync_state WHERE tbl='bags' AND row_id='p1'").first['content'];
    db.upsert(bag('p1', '4'));
    sale('s1', 'p1', '6');
    db.upsert(bag('ok', '1'));
    remote.rejectSizeIf = (o) => o.id == 's1';
    final r = await engine().sync();
    expect(remote.data['sales']!.isEmpty, isTrue);
    expect(remote.data['bags']!['p1']!['weight_grams'].toString(), startsWith('10'), reason: 'تعديل الكيس لم يُرفع بدون بيعه');
    expect(remote.data['bags']!.containsKey('ok'), isTrue);
    expect(r.quarantined, hasLength(1));
    // المعزول يبقى محليًّا كاملًا: البيع وتعديل الكيس المرتبط به لا يُفقدان
    expect(db.connection.select("SELECT 1 FROM sales WHERE id='s1'"), isNotEmpty, reason: 'البيع المعزول باقٍ محليًّا');
    expect(db.connection.select("SELECT weight_grams FROM bags WHERE id='p1'").first['weight_grams'].toString(), startsWith('4'), reason: 'تعديل الكيس باقٍ محليًّا');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='sales' AND row_id='s1'"), isEmpty, reason: 'بيع جديد بلا ربط = يُعاد');
    final pst = db.connection.select("SELECT content FROM sync_state WHERE tbl='bags' AND row_id='p1'");
    expect(pst, hasLength(1), reason: 'الربط القديم محفوظ');
    expect(pst.first['content'], p1State, reason: 'المحتوى المربوط = ما قبل التعديل حرفيًّا = التعديل معلّق');
  });

  test('خطأ رفع عام: لا نص استثناء خام للمستخدم بالعربي ولا بالإنجليزي، والتشخيص نوع فقط', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'SECRET-HOST-12345 stack trace';
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final r = await engine().sync();
    final all = r.failures.join(' ');
    expect(all, isNot(contains('SECRET')));
    expect(RegExp(r'[\u0600-\u06FF]').hasMatch(all), isFalse, reason: 'English UI must not show Arabic failure text');
    expect(all, contains('upload did not finish'));
    expect(r.diagnostics.join(' '), isNot(contains('SECRET')));
    expect(r.diagnostics, isNotEmpty);
    expect(db.connection.select("SELECT 1 FROM bags WHERE id='b1'"), isNotEmpty, reason: 'fatal path keeps local data');
    expect(db.connection.select("SELECT 1 FROM sync_state WHERE tbl='bags' AND row_id='b1'"), isEmpty, reason: 'no sync_state = stays pending');
  });
}
