import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/repositories.dart';
import 'package:mizan/src/engines/alert_engine.dart';

/// المستودعات المحلية تلف قواعد SQLite بنفس السلوك (تجهيز المزامنة بلا تغيير سلوك).
void main() {
  test('LocalBagsRepository يفويض لـ PortfolioDb', () async {
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    final repo = LocalBagsRepository(db);

    expect(await repo.count(), 0);
    await repo.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('10'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    expect(await repo.count(), 1);
    expect((await repo.loadAll()).single.id, 'b1');
    expect(await repo.remove('b1'), isTrue);
    expect(await repo.count(), 0);
  });

  test('LocalAlertRulesRepository يفويض لـ AlertsDb', () async {
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    final repo = LocalAlertRulesRepository(db);

    final rule = AlertRule(
      id: 'a1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('4000'),
    );
    await repo.upsertRule(rule);
    expect((await repo.loadRules()).single.id, 'a1');
    // نفس الشكل بمعرف آخر يُكتشف كمكرر؛ نفس المعرف مستثنى (409 ودية)
    expect(await repo.findDuplicate(rule), isNull);
    final twin = AlertRule(
      id: 'a2',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('4000'),
    );
    expect((await repo.findDuplicate(twin))?.id, 'a1');

    await repo.setActive('a1', false);
    expect((await repo.loadRules()).single.active, isFalse);

    expect(await repo.removeRule('a1'), isTrue);
    expect(await repo.loadRules(), isEmpty);
  });
}
