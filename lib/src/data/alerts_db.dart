import 'package:decimal/decimal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import '../engines/alert_engine.dart';

/// حدث إطلاق تنبيه (تبويب «اتفعلت»).
class AlertEvent {
  const AlertEvent({
    required this.id,
    required this.alertId,
    required this.priceEgp,
    required this.firedAt,
    this.read = false,
  });

  final String id;
  final String alertId;
  final Decimal priceEgp;
  final DateTime firedAt;
  final bool read;
}

/// مخزن التنبيهات المحلي على نفس قاعدة mizan.db بمعاملات وقيود سلامة.
class AlertsDb {
  AlertsDb._(this._db, {this.ownerId = 'local'});

  final Database _db;

  /// الاتصال الخام (للاختبارات وللاستعادة الذرية).
  Database get connection => _db;

  /// نطاق المالك — نفس عزل المحفظة: لا قاعدة ولا حدث يظهر خارج مالكه.
  final String ownerId;

  static Future<AlertsDb> open({String ownerId = 'local'}) async {
    final dir = await getApplicationDocumentsDirectory();
    return openAt(p.join(dir.path, 'mizan.db'), ownerId: ownerId);
  }

  static AlertsDb openAt(String path, {String ownerId = 'local'}) {
    final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
    final store = AlertsDb._(db, ownerId: ownerId);
    store._init();
    return store;
  }

  /// إصدار المخطط — نفس نمط ترحيل PortfolioDb. v1→v2: owner_id للعزل.
  static const int kSchemaVersion = 2;

  void _migrate() {
    var v = _db.userVersion;
    if (v > kSchemaVersion) {
      throw StateError('schema-newer-than-app: $v > $kSchemaVersion'); // diagnostic only: fatal on open, for logs/support
    }
    if (v == 0) {
      final hasAlerts = _db
          .select("SELECT name FROM sqlite_master WHERE type='table' AND name='alerts'")
          .isNotEmpty;
      if (!hasAlerts) {
        _db.userVersion = kSchemaVersion;
        return;
      }
      v = 1;
    }
    if (v == 1) {
      final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
      try {
        _db.execute("ALTER TABLE alerts ADD COLUMN owner_id TEXT NOT NULL DEFAULT 'local'");
        _db.execute("ALTER TABLE alert_events ADD COLUMN owner_id TEXT NOT NULL DEFAULT 'local'");
        _db.userVersion = 2;
        if (ownTx) _db.execute('COMMIT');
      } catch (_) {
        if (ownTx) _db.execute('ROLLBACK');
        rethrow;
      }
    }
  }

  /// يستخدم اتصالًا قائمًا (اتصال المحفظة) ليشارك معاملة واحدة معها في الاستعادة الذرية.
  /// يُنشئ الجداول إن غابت فقط ولا يرحّل: الترحيل يتم عند فتح القاعدة الأصلية.
  AlertsDb.sharingConnection(this._db, {this.ownerId = 'local'}) {
    _createTables();
  }

  void _init() {
    _migrate();
    _createTables();
  }

  void _createTables() {
    _db
      ..execute('PRAGMA journal_mode=WAL')
      ..execute('PRAGMA foreign_keys=ON')
      ..execute('''
        CREATE TABLE IF NOT EXISTS alerts (
          id TEXT PRIMARY KEY,
          owner_id TEXT NOT NULL DEFAULT 'local',
          asset_code TEXT NOT NULL,
          kind TEXT NOT NULL CHECK (kind IN ('threshold','changePct')),
          direction TEXT CHECK (direction IN ('above','below')),
          threshold_egp TEXT CHECK (threshold_egp IS NULL OR CAST(threshold_egp AS REAL) > 0),
          change_pct TEXT CHECK (change_pct IS NULL OR (CAST(change_pct AS REAL) > 0 AND CAST(change_pct AS REAL) <= 50)),
          basis TEXT NOT NULL DEFAULT 'raw' CHECK (basis IN ('raw','buy','sell')),
          cooldown_min INTEGER NOT NULL DEFAULT 60 CHECK (cooldown_min IN (15,30,60,1440)),
          active INTEGER NOT NULL DEFAULT 1,
          last_triggered_at TEXT,
          created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
          updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
        )
      ''')
      ..execute('''
        CREATE TABLE IF NOT EXISTS alert_events (
          id TEXT PRIMARY KEY,
          owner_id TEXT NOT NULL DEFAULT 'local',
          alert_id TEXT NOT NULL REFERENCES alerts(id) ON DELETE CASCADE,
          price_egp TEXT NOT NULL,
          fired_at TEXT NOT NULL,
          read INTEGER NOT NULL DEFAULT 0
        )
      ''')
      ..execute('CREATE INDEX IF NOT EXISTS idx_alert_events_fired ON alert_events (fired_at DESC)');
  }

  // ---- قواعد ----

  List<AlertRule> loadRules() => _db
      .select('SELECT * FROM alerts WHERE owner_id = ? ORDER BY created_at DESC, rowid DESC', [ownerId])
      .map(_rowToRule)
      .toList(growable: false);

  /// 7.5: تطابق النوع والأصل والاتجاه والحد والأساس مع تنبيه نشط = 409 ودية.
  AlertRule? findDuplicate(AlertRule rule) {
    final rows = _db.select(
      '''SELECT * FROM alerts WHERE owner_id = ? AND active = 1 AND id != ? AND asset_code = ? AND kind = ?
         AND IFNULL(direction,'') = IFNULL(?, '') AND IFNULL(threshold_egp,'') = IFNULL(?, '')
         AND IFNULL(change_pct,'') = IFNULL(?, '') AND basis = ?''',
      [
        ownerId,
        rule.id,
        rule.assetCode,
        rule.kind.name,
        rule.direction?.name,
        rule.thresholdEgp?.toString(),
        rule.changePct?.toString(),
        rule.basis.name,
      ],
    );
    return rows.isEmpty ? null : _rowToRule(rows.first);
  }

  void upsertRule(AlertRule rule) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      final existing = _db.select('SELECT owner_id FROM alerts WHERE id = ?', [rule.id]);
      if (existing.isNotEmpty && existing.first['owner_id'] != ownerId) {
        throw StateError('id-owned-by-other-owner'); // diagnostic only: sync_engine pre-handles this with a localized message; UI catches are generic
      }
      _db.execute(
        '''INSERT INTO alerts (id, owner_id, asset_code, kind, direction, threshold_egp, change_pct, basis, cooldown_min, active, last_triggered_at, created_at, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, COALESCE(?, strftime('%Y-%m-%dT%H:%M:%fZ','now')), strftime('%Y-%m-%dT%H:%M:%fZ','now'))
           ON CONFLICT(id) DO UPDATE SET
             asset_code = excluded.asset_code, kind = excluded.kind, direction = excluded.direction,
             threshold_egp = excluded.threshold_egp, change_pct = excluded.change_pct,
             basis = excluded.basis, cooldown_min = excluded.cooldown_min, active = excluded.active,
             last_triggered_at = excluded.last_triggered_at, updated_at = excluded.updated_at''',
        [
          rule.id,
          ownerId,
          rule.assetCode,
          rule.kind.name,
          rule.direction?.name,
          rule.thresholdEgp?.toString(),
          rule.changePct?.toString(),
          rule.basis.name,
          rule.cooldownMin,
          rule.active ? 1 : 0,
          rule.lastTriggeredAt?.toUtc().toIso8601String(),
          rule.createdAt?.toUtc().toIso8601String(),
        ],
      );
      if (ownTx) _db.execute('COMMIT');
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  bool removeRule(String id) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute('DELETE FROM alerts WHERE id = ? AND owner_id = ?', [id, ownerId]);
      final changed = _db.updatedRows > 0;
      if (ownTx) _db.execute('COMMIT');
      return changed;
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void setActive(String id, bool active) {
    final rule = loadRules().where((r) => r.id == id).firstOrNull;
    if (rule == null) return;
    upsertRule(AlertRule(
      id: rule.id,
      assetCode: rule.assetCode,
      kind: rule.kind,
      direction: rule.direction,
      thresholdEgp: rule.thresholdEgp,
      changePct: rule.changePct,
      basis: rule.basis,
      cooldownMin: rule.cooldownMin,
      lastTriggeredAt: rule.lastTriggeredAt,
      active: active,
    ));
  }

  // ---- أحداث ----

  List<AlertEvent> loadEvents() => _db
      .select('SELECT * FROM alert_events WHERE owner_id = ? ORDER BY fired_at DESC', [ownerId])
      .map((r) => AlertEvent(
            id: r['id'] as String,
            alertId: r['alert_id'] as String,
            priceEgp: Decimal.parse(r['price_egp'] as String),
            firedAt: DateTime.parse(r['fired_at'] as String),
            read: (r['read'] as int) == 1,
          ))
      .toList(growable: false);

  void recordEvent(AlertEvent event) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        'INSERT INTO alert_events (id, owner_id, alert_id, price_egp, fired_at) VALUES (?, ?, ?, ?, ?)',
        [event.id, ownerId, event.alertId, event.priceEgp.toString(), event.firedAt.toUtc().toIso8601String()],
      );
      _db.execute(
        "UPDATE alerts SET last_triggered_at = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ? AND owner_id = ?",
        [event.firedAt.toUtc().toIso8601String(), event.alertId, ownerId],
      );
      if (ownTx) _db.execute('COMMIT');
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void markAllRead() => _db.execute('UPDATE alert_events SET read = 1 WHERE owner_id = ?', [ownerId]);

  void close() => _db.close();

  static AlertRule _rowToRule(Row row) => AlertRule(
        id: row['id'] as String,
        assetCode: row['asset_code'] as String,
        kind: AlertKind.values.byName(row['kind'] as String),
        direction: (row['direction'] as String?) == null ? null : AlertDirection.values.byName(row['direction'] as String),
        thresholdEgp: (row['threshold_egp'] as String?) == null ? null : Decimal.parse(row['threshold_egp'] as String),
        changePct: (row['change_pct'] as String?) == null ? null : Decimal.parse(row['change_pct'] as String),
        basis: AlertBasis.values.byName(row['basis'] as String),
        cooldownMin: row['cooldown_min'] as int,
        active: (row['active'] as int) == 1,
        lastTriggeredAt:
            (row['last_triggered_at'] as String?) == null ? null : DateTime.parse(row['last_triggered_at'] as String),
        createdAt: DateTime.tryParse((row['created_at'] as String?) ?? ''),
      );
}
