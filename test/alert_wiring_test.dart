import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/engines/alert_engine.dart';

/// اختبار تكامل السلك (11.2): وصول لوحة أسعار عبر priceBoardProvider يفعّل
/// alertEvaluationProvider فيقيّم القواعد ويسجل الحدث في AlertsDb نفسها.
void main() {
  test('وصول لوحة جديدة يسجل حدثًا للقاعدة المتجاوزة', () async {
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(AlertRule(
      id: 'w1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('3000'), // تحت سعر الماكيت
    ));

    final container = ProviderContainer(overrides: [
      alertsDbProvider.overrideWith((ref) async => db),
    ]);
    addTearDown(container.dispose);

    // فعّل المستمع أولًا ثم اطلب اللوحة.
    container.read(alertEvaluationProvider);
    await container.read(priceBoardProvider.future);
    // اترك دورة الحدث الداخلية تكتمل (Future داخل المستمع).
    await Future<void>.delayed(const Duration(milliseconds: 100));

    final events = db.loadEvents();
    expect(events.length, 1);
    expect(events.single.alertId, 'w1');
    expect(events.single.priceEgp, isNotNull);
  });

  test('السلك لا يسجل شيئًا بلا قواعد نشطة', () async {
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    final container = ProviderContainer(overrides: [
      alertsDbProvider.overrideWith((ref) async => db),
    ]);
    addTearDown(container.dispose);

    container.read(alertEvaluationProvider);
    await container.read(priceBoardProvider.future);
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(db.loadEvents(), isEmpty);
  });
}
