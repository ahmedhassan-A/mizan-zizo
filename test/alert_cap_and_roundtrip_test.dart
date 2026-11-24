import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';

AlertRule _rule(String id, int i) => AlertRule(
    id: id,
    assetCode: 'GOLD_21',
    kind: AlertKind.threshold,
    direction: AlertDirection.above,
    thresholdEgp: Decimal.fromInt(1000 + i));

void main() {
  mergeTests();
  test('B1: 200 تنبيه يُحفظ و201 يُرفض محليًا بلا كتابة (يطابق trigger الخادم)', () async {
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    final c = ProviderContainer(overrides: [alertsDbProvider.overrideWith((ref) async => db)]);
    addTearDown(c.dispose);
    final n = c.read(alertRulesProvider.notifier);
    await c.read(alertRulesProvider.future);
    for (var i = 0; i < kMaxAlertRules; i++) {
      expect(await n.createOrDuplicate(_rule('alert-${1700000000000000 + i}', i)), isNull);
    }
    expect(db.loadRules().length, kMaxAlertRules);
    await expectLater(n.createOrDuplicate(_rule('alert-extra', 5000)), throwsA(isA<AlertLimitReached>()));
    expect(db.loadRules().length, kMaxAlertRules);
    // restore (تراجع عن حذف) لقاعدة موجودة لا يُحسب زيادة
    final existing = db.loadRules().first;
    await n.restore(existing);
    expect(db.loadRules().length, kMaxAlertRules);
  });

  test('B4: المعرفات التي يولّدها التطبيق (alert-/sale-/bag/goal) تمر في نسخة احتياطية ثم استرجاع', () {
    final pf = PortfolioDb.openAt(':memory:');
    addTearDown(pf.close);
    final al = AlertsDb.sharingConnection(pf.connection);
    final us = DateTime.now().microsecondsSinceEpoch;
    pf.upsert(Bag(
        id: 'bag-$us',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('12.345678'),
        paidEgpPerGram: Decimal.parse('3500.5'),
        makingPaidEgp: Decimal.zero,
        boughtAt: DateTime.utc(2026, 5, 1),
        note: ''));
    pf.upsertGoal(Goal(id: 'goal-$us', metal: 'GOLD', targetGrams: Decimal.parse('200'), name: 'x', assetCode: 'GOLD_21'));
    al.upsertRule(_rule('alert-$us', 1));
    final text = encodeBackup(readSnapshot(pf), now: DateTime.utc(2026, 11, 24));
    final back = decodeBackup(text);
    expect(back.snapshot.bags.single.id, 'bag-$us');
    expect(back.snapshot.alerts.single.id, 'alert-$us');
    expect(back.snapshot.goals.single.id, 'goal-$us');
    // معرّف حدث التنبيه الأطول: evt-<micros>-alert-<micros> يتسع في 64 حرفًا
    expect('evt-$us-alert-$us'.length, lessThanOrEqualTo(64));
    expect(RegExp(r'^[A-Za-z0-9_.:-]{1,64}$').hasMatch('evt-$us-alert-$us'), isTrue);
  });
}

void mergeTests() {
  BackupSnapshot snapWith(List<AlertRule> rules) {
    final pf = PortfolioDb.openAt(':memory:');
    addTearDown(pf.close);
    final al = AlertsDb.sharingConnection(pf.connection);
    for (final r in rules) {
      al.upsertRule(r);
    }
    return readSnapshot(pf);
  }

  List<AlertRule> mk(String p, int n) => [for (var i = 0; i < n; i++) _rule('$p$i', i)];

  test('دمج 150 محلي + 150 جديد: يُرفض كله قبل أي كتابة بلا اقتطاع', () {
    final pf = PortfolioDb.openAt(':memory:');
    addTearDown(pf.close);
    final al = AlertsDb.sharingConnection(pf.connection);
    for (final r in mk('loc', 150)) {
      al.upsertRule(r);
    }
    final inc = snapWith(mk('inc', 150));
    expect(() => applyRestore(pf, inc, RestoreMode.merge), throwsA(isA<BackupFormatException>()));
    expect(al.loadRules().length, 150);
  });

  test('دمج فيه معرّفات مكررة: لا يُحسب المكرر ويُقبل ضمن السقف', () {
    final pf = PortfolioDb.openAt(':memory:');
    addTearDown(pf.close);
    final al = AlertsDb.sharingConnection(pf.connection);
    for (final r in mk('same', 190)) {
      al.upsertRule(r);
    }
    final inc = snapWith([...mk('same', 190), ...mk('new', 10)]);
    applyRestore(pf, inc, RestoreMode.merge);
    expect(al.loadRules().length, 200);
  });

  test('B4: نواتج المحرك بدقة 28 (تكلفة/ربح بيع) تمر في النسخ والاسترجاع', () {
    final pf = PortfolioDb.openAt(':memory:');
    addTearDown(pf.close);
    final third = (Decimal.fromInt(3500) / Decimal.fromInt(3)).toDecimal(scaleOnInfinitePrecision: 28);
    pf.upsert(Bag(
        id: 'bag-1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('3'), paidEgpPerGram: Decimal.parse('3500'),
        makingPaidEgp: Decimal.zero, boughtAt: DateTime.utc(2026, 5, 1), note: ''));
    pf.restoreSale(Sale(
        id: 'sale-1', bagId: 'bag-1', assetCode: 'GOLD_21', soldGrams: Decimal.parse('1'), grossEgp: Decimal.parse('4000'),
        feesEgp: Decimal.zero, costBasisEgp: third, realizedProfitEgp: Decimal.parse('4000') - third, soldAt: DateTime.utc(2026, 6, 1)));
    final back = decodeBackup(encodeBackup(readSnapshot(pf), now: DateTime.utc(2026, 11, 24)));
    expect(back.snapshot.sales.single.costBasisEgp, third);
  });
}
