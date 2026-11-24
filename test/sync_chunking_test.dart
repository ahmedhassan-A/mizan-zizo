import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';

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

  test('one atomic unit above the server hard cap: terminal clear error, nothing pushed', () async {
    db.upsert(bag('b1', '1000'));
    await engine().sync();
    remote.pushLog.clear();
    for (var i = 0; i < 501; i++) {
      sale('s$i', 'b1', '1');
    }
    db.upsert(bag('b1', '400'));
    final r = await engine().sync();
    expect(r.ok, isFalse);
    expect(remote.pushLog, isEmpty);
    expect(r.failures.join(' '), contains('أكبر من الحد'));
  });

  test('server size-cap error is reported as a size problem, not as the alerts limit', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'sync_cap_changes: too many changes';
    final r = await engine().sync();
    expect(r.failures.join(' '), contains('حد الحجم'));
    expect(r.failures.join(' '), isNot(contains('التنبيهات')));
  });

  test('bare 54000 without the alerts text is not mapped to the alerts guidance', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'PostgrestException code 54000 program limit';
    final r = await engine().sync();
    expect(r.failures.join(' '), isNot(contains('التنبيهات')));
  });

  test('real alerts cap text still maps to the alerts guidance', () async {
    db.upsert(bag('b1', '1'));
    remote.throwOnPush = 1;
    remote.throwMessage = 'too many alerts';
    final r = await engine().sync();
    expect(r.failures.join(' '), contains('التنبيهات'));
  });
}
