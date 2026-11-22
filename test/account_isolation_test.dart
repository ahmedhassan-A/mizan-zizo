import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:sqlite3/sqlite3.dart';

/// اختبارات عزل الحسابات محليًّا + ترحيل v1→v2 — هويات اختبار فقط، بلا أي
/// محاكاة دخول إنتاجي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String tempDb(String name) {
    final f = File('${Directory.systemTemp.path}/$name');
    if (f.existsSync()) f.deleteSync();
    return f.path;
  }

  Bag bag(String id) => Bag(
        id: id,
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('10'),
        paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 11, 1),
      );

  AlertRule rule(String id) => AlertRule(
        id: id,
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        direction: AlertDirection.above,
        thresholdEgp: Decimal.parse('4000'),
      );

  test('ترحيل v1→v2: بيانات قديمة تنجو وتكسب owner_id=local', () {
    final path = tempDb('mizan_mig_v1.db');
    // قاعدة بمخطط الإصدار الأول الحقيقي (بلا owner_id).
    final raw = sqlite3.open(path);
    raw.execute('''
      CREATE TABLE bags (
        id TEXT PRIMARY KEY,
        weight_grams TEXT NOT NULL,
        asset_code TEXT NOT NULL,
        paid_egp_per_gram TEXT NOT NULL,
        making_paid_egp TEXT NOT NULL DEFAULT '0',
        bought_at TEXT NOT NULL,
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL DEFAULT ''
      )
    ''');
    raw.execute('''
      CREATE TABLE valuation_snapshots (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        captured_day TEXT NOT NULL UNIQUE,
        total_egp TEXT NOT NULL,
        stamp TEXT NOT NULL DEFAULT 'demo'
      )
    ''');
    raw.execute(
        "INSERT INTO bags (id, weight_grams, asset_code, paid_egp_per_gram, bought_at) VALUES ('old1', '10', 'GOLD_21', '3000', '2026-11-01T00:00:00.000Z')");
    raw.execute(
        "INSERT INTO valuation_snapshots (captured_day, total_egp, stamp) VALUES ('2026-11-10', '30000', 'demo')");
    raw.userVersion = 1;
    raw.execute('CREATE TABLE goals (id TEXT PRIMARY KEY, metal TEXT NOT NULL, target_grams TEXT NOT NULL, name TEXT NOT NULL DEFAULT \'\', created_at TEXT NOT NULL DEFAULT \'\', updated_at TEXT NOT NULL DEFAULT \'\')');
    raw.execute('CREATE TABLE sales (id TEXT PRIMARY KEY, bag_id TEXT NOT NULL, asset_code TEXT NOT NULL, sold_grams TEXT NOT NULL, gross_egp TEXT NOT NULL, fees_egp TEXT NOT NULL DEFAULT \'0\', cost_basis_egp TEXT NOT NULL, realized_profit_egp TEXT NOT NULL, sold_at TEXT NOT NULL, created_at TEXT NOT NULL DEFAULT \'\')');
    raw.close();

    final db = PortfolioDb.openAt(path);
    expect(db.loadAll().single.id, 'old1');
    // اللقطة رُحّلت وتُقرأ بمفتاح (مالك، يوم).
    final snap = db.oldestSnapshot(minAge: Duration.zero, now: DateTime.utc(2026, 11, 22), stamp: 'demo');
    expect(snap, isNotNull);
    expect(snap!.totalEgp, Decimal.parse('30000'));
    expect(rawVersion(path), 2);
    db.close();
    File(path).deleteSync();
  });

  test('عزل: مالكان على نفس الجهاز لا يرى أحدهما سجلات الآخر', () {
    final path = tempDb('mizan_iso.db');
    final a = PortfolioDb.openAt(path, ownerId: 'u:a@test.local');
    final b = PortfolioDb.openAt(path, ownerId: 'u:b@test.local');

    a.upsert(bag('a1'));
    a.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100')));
    a.recordSnapshot(Decimal.parse('30000'), now: DateTime.utc(2026, 11, 1), stamp: 'demo');

    expect(b.loadAll(), isEmpty);
    expect(b.loadGoals(), isEmpty);
    expect(b.oldestSnapshot(minAge: Duration.zero, now: DateTime.utc(2026, 11, 2), stamp: 'demo'), isNull);
    expect(b.count, 0);

    // b يكتب بياناته؛ لقطة نفس اليوم للمالكين تتعايش.
    b.upsert(bag('b1'));
    b.recordSnapshot(Decimal.parse('9999'), now: DateTime.utc(2026, 11, 1), stamp: 'demo');

    a.close();
    b.close();

    final a2 = PortfolioDb.openAt(path, ownerId: 'u:a@test.local');
    expect(a2.loadAll().map((x) => x.id).toList(), ['a1']);
    expect(a2.loadGoals().single.id, 'g1');
    // لقطة a لم تمسّها لقطة b لنفس اليوم.
    final snapA = a2.oldestSnapshot(minAge: Duration.zero, now: DateTime.utc(2026, 11, 2), stamp: 'demo');
    expect(snapA!.totalEgp, Decimal.parse('30000'));
    // حذف بقعة b بمعرف a لا يحدث: المعرف غير مرئي لـ b أصلًا، والحذف مقيد بالمالك.
    final b2 = PortfolioDb.openAt(path, ownerId: 'u:b@test.local');
    expect(b2.remove('a1'), isFalse);
    expect(a2.loadAll().single.id, 'a1');
    a2.close();
    b2.close();
    File(path).deleteSync();
  });

  test('خروج الضيف/التبديل لا يمسح بيانات المالك المحلي', () {
    final path = tempDb('mizan_guest.db');
    var db = PortfolioDb.openAt(path, ownerId: 'local'); // ضيف
    db.upsert(bag('guest1'));
    db.close();

    db = PortfolioDb.openAt(path, ownerId: 'u:test@example.com'); // دخول اختباري
    expect(db.loadAll(), isEmpty);
    db.close();

    db = PortfolioDb.openAt(path, ownerId: 'local'); // عودة للضيف
    expect(db.loadAll().single.id, 'guest1');
    db.close();
    File(path).deleteSync();
  });

  test('عزل التنبيهات: قواعد وأحداث المالك لا تظهر لغيره وحذفه محمي', () {
    final path = tempDb('mizan_iso_alerts.db');
    final a = AlertsDb.openAt(path, ownerId: 'u:a@test.local');
    final b = AlertsDb.openAt(path, ownerId: 'u:b@test.local');

    a.upsertRule(rule('r1'));
    expect(b.loadRules(), isEmpty);
    expect(b.removeRule('r1'), isFalse);
    expect(a.loadRules().single.id, 'r1');

    a.close();
    b.close();
    File(path).deleteSync();
  });

  test('ترحيل تنبيهات v1→v2 يحفظ القواعد القائمة', () {
    final path = tempDb('mizan_mig_alerts.db');
    final raw = sqlite3.open(path);
    raw.execute('''
      CREATE TABLE alerts (
        id TEXT PRIMARY KEY,
        asset_code TEXT NOT NULL,
        kind TEXT NOT NULL,
        direction TEXT,
        threshold_egp TEXT,
        change_pct TEXT,
        basis TEXT NOT NULL DEFAULT 'raw',
        cooldown_min INTEGER NOT NULL DEFAULT 60,
        active INTEGER NOT NULL DEFAULT 1,
        last_triggered_at TEXT,
        created_at TEXT NOT NULL DEFAULT '',
        updated_at TEXT NOT NULL DEFAULT ''
      )
    ''');
    raw.execute('''
      CREATE TABLE alert_events (
        id TEXT PRIMARY KEY,
        alert_id TEXT NOT NULL,
        price_egp TEXT NOT NULL,
        fired_at TEXT NOT NULL,
        read INTEGER NOT NULL DEFAULT 0
      )
    ''');
    raw.execute(
        "INSERT INTO alerts (id, asset_code, kind, direction, threshold_egp) VALUES ('r0', 'GOLD_21', 'threshold', 'above', '4000')");
    raw.userVersion = 1;
    raw.close();

    final db = AlertsDb.openAt(path);
    expect(db.loadRules().single.id, 'r0');
    expect(rawVersion(path), 2);
    db.close();
    File(path).deleteSync();
  });
}

int rawVersion(String path) {
  final raw = sqlite3.open(path);
  final v = raw.userVersion;
  raw.close();
  return v;
}
