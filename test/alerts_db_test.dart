import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late AlertsDb db;

  setUp(() => db = AlertsDb.openAt(':memory:'));
  tearDown(() => db.close());

  AlertRule rule(String id,
          {String asset = 'GOLD_21',
          AlertDirection? dir = AlertDirection.above,
          String threshold = '4000',
          AlertBasis basis = AlertBasis.raw,
          bool active = true}) =>
      AlertRule(
        id: id,
        assetCode: asset,
        kind: AlertKind.threshold,
        direction: dir,
        thresholdEgp: threshold.isEmpty ? null : Decimal.parse(threshold),
        basis: basis,
        active: active,
      );

  test('حفظ واسترجاع قاعدة بكل حقولها', () {
    db.upsertRule(rule('a1'));
    final all = db.loadRules();
    expect(all.single.direction, AlertDirection.above);
    expect(all.single.thresholdEgp, Decimal.parse('4000'));
    expect(all.single.basis, AlertBasis.raw);
    expect(all.single.cooldownMin, 60);
  });

  test('الكشف عن المطابق النشط (409) يحترم كل الأبعاد', () {
    db.upsertRule(rule('a1'));
    expect(db.findDuplicate(rule('a2'))?.id, 'a1'); // نفس المواصفات
    expect(db.findDuplicate(rule('a2', threshold: '4100')), isNull);
    expect(db.findDuplicate(rule('a2', dir: AlertDirection.below)), isNull);
    expect(db.findDuplicate(rule('a2', basis: AlertBasis.buy)), isNull);
    expect(db.findDuplicate(rule('a2', asset: 'GOLD_18')), isNull);
    // مطابق لكن الأصلي معطل: لا 409
    db.setActive('a1', false);
    expect(db.findDuplicate(rule('a2')), isNull);
  });

  test('قيد السلامة يرفض حدًّا سالبًا ونسبة فوق 50 ويرجع المعاملة', () {
    expect(() => db.upsertRule(rule('bad', threshold: '-5')), throwsA(isA<SqliteException>()));
    expect(
        () => db.upsertRule(AlertRule(
            id: 'bad2', assetCode: 'GOLD_21', kind: AlertKind.changePct, changePct: Decimal.parse('60'))),
        throwsA(isA<SqliteException>()));
    expect(db.loadRules(), isEmpty);
  });

  test('التهدئة مقيدة بالخيارات الأربعة', () {
    expect(
        () => db.upsertRule(AlertRule(
            id: 'bad3',
            assetCode: 'GOLD_21',
            kind: AlertKind.threshold,
            direction: AlertDirection.above,
            thresholdEgp: Decimal.parse('4000'),
            cooldownMin: 45)),
        throwsA(isA<SqliteException>()));
  });

  test('تسجيل حدث يحدث آخر تفعيل ويظهر في «اتفعلت»', () {
    db.upsertRule(rule('a1'));
    db.recordEvent(AlertEvent(
      id: 'e1',
      alertId: 'a1',
      priceEgp: Decimal.parse('4050'),
      firedAt: DateTime.utc(2026, 11, 22, 10),
    ));
    expect(db.loadRules().single.lastTriggeredAt, DateTime.utc(2026, 11, 22, 10));
    final events = db.loadEvents();
    expect(events.single.read, isFalse);
    db.markAllRead();
    expect(db.loadEvents().single.read, isTrue);
  });

  test('حذف قاعدة يحذف أحداثها (cascade)', () {
    db.upsertRule(rule('a1'));
    db.recordEvent(AlertEvent(
        id: 'e1', alertId: 'a1', priceEgp: Decimal.parse('4050'), firedAt: DateTime.utc(2026, 11, 22)));
    expect(db.removeRule('a1'), isTrue);
    expect(db.loadEvents(), isEmpty);
  });
}
