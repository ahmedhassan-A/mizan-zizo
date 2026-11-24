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
