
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

  void _init() {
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
          'CREATE INDEX IF NOT EXISTS idx_bags_bought_at ON bags (bought_at)');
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
