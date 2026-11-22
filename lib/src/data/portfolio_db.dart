
import 'package:decimal/decimal.dart';

import '../core/assets/catalog.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// خرجة ذهب واحدة في المحفظة: وزن وعيار وسعر شراء وتاريخ (13.2).
/// الفلوس تُخزن نصًّا عشريًّا دقيقًا لا أعدادًا عائمة (مبدأ الوثيقة: التخزين والنقل والحساب).
class Bag {
  Bag({
    required this.id,
    required this.assetCode,
    required this.weightGrams,
    required this.paidEgpPerGram,
    required this.boughtAt,
    Decimal? makingPaidEgp,
    this.note = '',
  }) : makingPaidEgp = makingPaidEgp ?? Decimal.zero;

  final String id;

  /// كود الأصل من الكتالوج (ذهب بعياراته وفضة بنقاوتها) — 7.4 جدول الحقول.
  final String assetCode;
  final Decimal weightGrams;
  final Decimal paidEgpPerGram;

  /// المصنعية المدفوعة وقت الشراء (اختياري) — تدخل في التكلفة لا في سعر الجرام (9.4 بند 4).
  final Decimal makingPaidEgp;
  final DateTime boughtAt;
  final String note;

  /// الخالص بالجرام: الوزن × معامل العيار أو النقاء حسب نوع الأصل.
  Decimal get pureGrams {
    final asset = kAssetByCode[assetCode];
    if (asset == null) return Decimal.zero;
    final factor = asset.kind == AssetKind.goldGram
        ? AssetConstants.karatFactor(asset.karat!)
        : asset.kind == AssetKind.silverGram
            ? AssetConstants.purityFactor(asset.purity!)
            : Decimal.one;
    return weightGrams * factor;
  }
}

/// هدف ادخار بالوزن (19.3): معدن ووزن مستهدف بالجرام، اسم اختياري.
/// لا تاريخ مستهدف ولا عائد متوقع — بالتصميم.
class Goal {
  Goal({
    required this.id,
    required this.metal,
    required this.targetGrams,
    this.name = '',
  });

  final String id;

  /// 'GOLD' أو 'SILVER' — الهدف على المعدن لا على عيار بعينه.
  final String metal;
  final Decimal targetGrams;
  final String name;
}

/// عملية بيع مسجلة (19.7): تُخزن محسوبة بالكامل (تكلفة وربح محقق) لحظة البيع.
class Sale {
  Sale({
    required this.id,
    required this.bagId,
    required this.assetCode,
    required this.soldGrams,
    required this.grossEgp,
    required this.costBasisEgp,
    required this.realizedProfitEgp,
    required this.soldAt,
    Decimal? feesEgp,
  }) : feesEgp = feesEgp ?? Decimal.zero;

  final String id;
  final String bagId;
  final String assetCode;
  final Decimal soldGrams;
  final Decimal grossEgp;
  final Decimal feesEgp;
  final Decimal costBasisEgp;
  final Decimal realizedProfitEgp;
  final DateTime soldAt;
}

/// مخزن المحفظة المحلي على SQLite (لا shared_preferences لسجلات مالية):
/// معاملات ذرية، قيود سلامة CHECK على المدخلات، وWAL للاتساق عند الإيقاف المفاجئ.
/// المزامنة مع سوبا بيز لاحقًا فوق نفس المخطط بعد قرار المالك.
class PortfolioDb {
  PortfolioDb._(this._db);

  final Database _db;

  /// يفتح قاعدة الإنتاج في دليل مستندات التطبيق.
  static Future<PortfolioDb> open() async {
    final dir = await getApplicationDocumentsDirectory();
    return openAt(p.join(dir.path, 'mizan.db'));
  }

  /// يفتح قاعدة في مسار محدد (أو :memory: للاختبارات).
  static PortfolioDb openAt(String path) {
    final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
    final store = PortfolioDb._(db);
    store._init();
    return store;
  }

  /// إصدار المخطط الحالي. كل تغيير لاحق يزيده ويضيف خطوة ترحيل في [_migrate] —
  /// لا تُعاد كتابة CREATE TABLE فوق بيانات قائمة بلا ترحيل صريح.
  static const int kSchemaVersion = 1;

  /// الترحيل بين الإصدارات: user_version 0 (قاعدة قديمة بلا إصدار) تُعامل كـ1
  /// لأن المخطط الحالي هو الإصدار الأول؛ الترقيات المستقبلية تُضاف هنا بخطوات
  /// متسلسلة داخل معاملة حتى لا تبقى قاعدة بين إصدارين عند فشل منتصف الترحيل.
  void _migrate() {
    final v = _db.userVersion;
    if (v > kSchemaVersion) {
      throw StateError('إصدار قاعدة أحدث من التطبيق: $v > $kSchemaVersion');
    }
    // v == 0: إما قاعدة جديدة أو ما قبل الترقيم؛ المخطط الحالي هو 1.
    _db.userVersion = kSchemaVersion;
  }

  void _init() {
    _migrate();
    _db
      ..execute('PRAGMA journal_mode=WAL')
      ..execute('PRAGMA foreign_keys=ON')
      ..execute('''
        CREATE TABLE IF NOT EXISTS bags (
          id TEXT PRIMARY KEY,
          weight_grams TEXT NOT NULL CHECK (CAST(weight_grams AS REAL) > 0),
          asset_code TEXT NOT NULL CHECK (asset_code IN ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800')),
          paid_egp_per_gram TEXT NOT NULL CHECK (CAST(paid_egp_per_gram AS REAL) >= 0),
          making_paid_egp TEXT NOT NULL DEFAULT '0' CHECK (CAST(making_paid_egp AS REAL) >= 0),
          bought_at TEXT NOT NULL,
          note TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
          updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
        )
      ''')
      ..execute(
          'CREATE INDEX IF NOT EXISTS idx_bags_bought_at ON bags (bought_at)')
      ..execute('''
        CREATE TABLE IF NOT EXISTS goals (
          id TEXT PRIMARY KEY,
          metal TEXT NOT NULL CHECK (metal IN ('GOLD','SILVER')),
          target_grams TEXT NOT NULL CHECK (CAST(target_grams AS REAL) > 0),
          name TEXT NOT NULL DEFAULT '',
          created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
          updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
        )
      ''')
      ..execute('''
        CREATE TABLE IF NOT EXISTS sales (
          id TEXT PRIMARY KEY,
          bag_id TEXT NOT NULL,
          asset_code TEXT NOT NULL CHECK (asset_code IN ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800')),
          sold_grams TEXT NOT NULL CHECK (CAST(sold_grams AS REAL) > 0),
          gross_egp TEXT NOT NULL CHECK (CAST(gross_egp AS REAL) >= 0),
          fees_egp TEXT NOT NULL DEFAULT '0' CHECK (CAST(fees_egp AS REAL) >= 0),
          cost_basis_egp TEXT NOT NULL,
          realized_profit_egp TEXT NOT NULL,
          sold_at TEXT NOT NULL,
          created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
        )
      ''')
      ..execute(
          'CREATE INDEX IF NOT EXISTS idx_sales_sold_at ON sales (sold_at)')
      ..execute('''
        CREATE TABLE IF NOT EXISTS valuation_snapshots (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          captured_day TEXT NOT NULL UNIQUE,
          total_egp TEXT NOT NULL CHECK (CAST(total_egp AS REAL) >= 0),
          stamp TEXT NOT NULL DEFAULT 'demo' CHECK (stamp IN ('global','local','demo'))
        )
      ''');
  }

  List<Bag> loadAll() => _db
      .select('SELECT * FROM bags ORDER BY bought_at DESC, rowid DESC')
      .map(_rowToBag)
      .toList(growable: false);

  /// إدخال أو تحديث ذري داخل معاملة؛ الفشل يرجع كل شيء.
  void upsert(Bag bag) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        '''INSERT INTO bags (id, asset_code, weight_grams, paid_egp_per_gram, making_paid_egp, bought_at, note, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
           ON CONFLICT(id) DO UPDATE SET
             asset_code = excluded.asset_code,
             weight_grams = excluded.weight_grams,
             paid_egp_per_gram = excluded.paid_egp_per_gram,
             making_paid_egp = excluded.making_paid_egp,
             bought_at = excluded.bought_at,
             note = excluded.note,
             updated_at = excluded.updated_at''',
        [
          bag.id,
          bag.assetCode,
          bag.weightGrams.toString(),
          bag.paidEgpPerGram.toString(),
          bag.makingPaidEgp.toString(),
          bag.boughtAt.toUtc().toIso8601String(),
          bag.note,
        ],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  bool remove(String id) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute('DELETE FROM bags WHERE id = ?', [id]);
      final changed = _db.updatedRows > 0;
      _db.execute('COMMIT');
      return changed;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // — الأهداف (19.3) —

  List<Goal> loadGoals() => _db
      .select('SELECT * FROM goals ORDER BY rowid')
      .map((r) => Goal(
            id: r['id'] as String,
            metal: r['metal'] as String,
            targetGrams: Decimal.parse(r['target_grams'] as String),
            name: r['name'] as String,
          ))
      .toList(growable: false);

  void upsertGoal(Goal goal) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        '''INSERT INTO goals (id, metal, target_grams, name, updated_at)
           VALUES (?, ?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
           ON CONFLICT(id) DO UPDATE SET
             metal = excluded.metal,
             target_grams = excluded.target_grams,
             name = excluded.name,
             updated_at = excluded.updated_at''',
        [goal.id, goal.metal, goal.targetGrams.toString(), goal.name],
      );
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  bool removeGoal(String id) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute('DELETE FROM goals WHERE id = ?', [id]);
      final changed = _db.updatedRows > 0;
      _db.execute('COMMIT');
      return changed;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // — عمليات البيع (19.7) —

  List<Sale> loadSales() => _db
      .select('SELECT * FROM sales ORDER BY sold_at DESC, rowid DESC')
      .map((r) => Sale(
            id: r['id'] as String,
            bagId: r['bag_id'] as String,
            assetCode: r['asset_code'] as String,
            soldGrams: Decimal.parse(r['sold_grams'] as String),
            grossEgp: Decimal.parse(r['gross_egp'] as String),
            feesEgp: Decimal.parse(r['fees_egp'] as String),
            costBasisEgp: Decimal.parse(r['cost_basis_egp'] as String),
            realizedProfitEgp: Decimal.parse(r['realized_profit_egp'] as String),
            soldAt: DateTime.parse(r['sold_at'] as String),
          ))
      .toList(growable: false);

  /// تسجيل بيع ذري: يُدخل العملية ويحدّث وزن القطعة أو يحذفها عند البيع الكلي،
  /// في معاملة واحدة — لا يُسجَّل بيع بلا أثره على القطعة ولا العكس.
  void applySale(Sale sale, {Decimal? remainingGrams}) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        '''INSERT INTO sales (id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)''',
        [
          sale.id,
          sale.bagId,
          sale.assetCode,
          sale.soldGrams.toString(),
          sale.grossEgp.toString(),
          sale.feesEgp.toString(),
          sale.costBasisEgp.toString(),
          sale.realizedProfitEgp.toString(),
          sale.soldAt.toUtc().toIso8601String(),
        ],
      );
      if (remainingGrams == null) {
        _db.execute('DELETE FROM bags WHERE id = ?', [sale.bagId]);
      } else {
        _db.execute(
          "UPDATE bags SET weight_grams = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ?",
          [remainingGrams.toString(), sale.bagId],
        );
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // — لقطات قيمة المحفظة للملخص الأسبوعي (19.6) —
  // لقطة واحدة في اليوم؛ لا تاريخ مُصطنع: الملخص لا يظهر قبل أسبوع من أول استعمال حقيقي.

  /// يسجل لقطة اليوم (تحديث لو موجودة) بقيمة إجمالية محسوبة من أسعار اللحظة.
  /// [stamp] يحفظ مصدر الأسعار لحظة اللقطة — لا يُخلط تاريخ تجريبي بمقارنة حقيقية أبدًا.
  void recordSnapshot(Decimal totalEgp, {DateTime? now, String stamp = 'demo'}) {
    final day = (now ?? DateTime.now()).toUtc().toIso8601String().substring(0, 10);
    _db.execute(
      '''INSERT INTO valuation_snapshots (captured_day, total_egp, stamp) VALUES (?, ?, ?)
         ON CONFLICT(captured_day) DO UPDATE SET total_egp = excluded.total_egp, stamp = excluded.stamp''',
      [day, totalEgp.toString(), stamp],
    );
  }

  /// أقدم لقطة أقدم من [minAge] (افتراضيًّا 7 أيام) بنفس [stamp] المطلوب وإلا null.
  ({String day, Decimal totalEgp})? oldestSnapshot({
    Duration minAge = const Duration(days: 7),
    DateTime? now,
    String stamp = 'demo',
  }) {
    final cutoff = (now ?? DateTime.now()).toUtc().subtract(minAge).toIso8601String().substring(0, 10);
    final rows = _db.select(
      'SELECT captured_day, total_egp FROM valuation_snapshots WHERE captured_day <= ? AND stamp = ? ORDER BY captured_day LIMIT 1',
      [cutoff, stamp],
    );
    if (rows.isEmpty) return null;
    return (day: rows.first['captured_day'] as String, totalEgp: Decimal.parse(rows.first['total_egp'] as String));
  }

  int get count => _db.select('SELECT COUNT(*) AS c FROM bags').first['c'] as int;

  void close() => _db.close();

  static Bag _rowToBag(Row row) => Bag(
        id: row['id'] as String,
        assetCode: row['asset_code'] as String,
        weightGrams: Decimal.parse(row['weight_grams'] as String),
        paidEgpPerGram: Decimal.parse(row['paid_egp_per_gram'] as String),
        makingPaidEgp: Decimal.parse(row['making_paid_egp'] as String),
        boughtAt: DateTime.parse(row['bought_at'] as String),
        note: row['note'] as String,
      );
}
