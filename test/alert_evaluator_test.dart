import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alert_evaluator.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/pricing/derive.dart';
import 'package:mizan/src/pricing/models.dart';


void main() {
  late AlertsDb db;
  late AlertEvaluator evaluator;

  setUp(() {
    db = AlertsDb.openAt(':memory:');
    evaluator = AlertEvaluator(db);
  });
  tearDown(() => db.close());

  SpotBundle spotAt(DateTime t) {
    return SpotBundle(
      xauUsd: Decimal.parse('2600'),
      xagUsd: Decimal.parse('31'),
      usdEgp: Decimal.parse('50'),
      fxToEgp: const {},
      capturedAt: t,
      stamp: SourceStamp.demo,
    );
  }

  PriceBoard boardAt(DateTime t, {DateTime? now}) => PriceDeriver(PricingConfig.defaults)
      .derive(spotAt(t), prevCloseEgp: const <String, Decimal>{}, now: now ?? t);

  test('معيار القبول 1: تجاوز الحد يطلق حدثًا واحدًا فقط خلال التهدئة', () {
    final t0 = DateTime.utc(2026, 11, 22, 12);
    db.upsertRule(AlertRule(
      id: 'a1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('3000'), // تحت سعر الماكيت 3,657
    ));
    final fired1 = evaluator.evaluateAll(boardAt(t0), now: t0.add(const Duration(minutes: 5)));
    expect(fired1.length, 1);
    expect(fired1.single.priceEgp, isNotNull);
    // إعادة التقييم خلال 60 دقيقة: لا إطلاق ثانٍ
    final fired2 = evaluator.evaluateAll(boardAt(t0), now: t0.add(const Duration(minutes: 30)));
    expect(fired2, isEmpty);
    // بعد التهدئة يطلق من جديد (66 دقيقة من الإطلاق الأول عند t0+5)
    final fired3 = evaluator.evaluateAll(boardAt(t0), now: t0.add(const Duration(minutes: 66)));
    expect(fired3.length, 1);
    expect(db.loadEvents().length, 2);
  });

  test('معيار القبول 2: قِدم الأسعار يجمد التقييم', () {
    final old = DateTime.utc(2026, 11, 20, 12); // أقدم من نافذة outdated
    db.upsertRule(AlertRule(
      id: 'a1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('3000'),
    ));
    final fired = evaluator.evaluateAll(boardAt(old, now: DateTime.utc(2026, 11, 22, 12)), now: DateTime.utc(2026, 11, 22, 12));
    expect(fired, isEmpty);
    expect(db.loadEvents(), isEmpty);
  });

  test('القاعدة المعطلة لا تطلق', () {
    db.upsertRule(AlertRule(
      id: 'a1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('3000'),
      active: false,
    ));
    final fired = evaluator.evaluateAll(boardAt(DateTime.utc(2026, 11, 22, 12)), now: DateTime.utc(2026, 11, 22, 12, 5));
    expect(fired, isEmpty);
  });
}
