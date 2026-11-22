
import 'package:decimal/decimal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// خرجة ذهب واحدة في المحفظة: وزن وعيار وسعر شراء وتاريخ (13.2).
/// الفلوس تُخزن نصًّا عشريًّا دقيقًا لا أعدادًا عائمة (مبدأ الوثيقة: التخزين والنقل والحساب).
class Bag {
  const Bag({
    required this.id,
    required this.weightGrams,
    required this.karat,
    required this.paidEgpPerGram,
    required this.boughtAt,
    this.note = '',
  });

  final String id;
  final Decimal weightGrams;
  final int karat;
  final Decimal paidEgpPerGram;
  final DateTime boughtAt;
  final String note;

  Decimal get pureGrams =>
      (weightGrams * Decimal.fromInt(karat) / Decimal.fromInt(24))
          .toDecimal(scaleOnInfinitePrecision: 28);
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
          karat INTEGER NOT NULL CHECK (karat IN (14, 18, 21, 22, 24)),
          paid_egp_per_gram TEXT NOT NULL CHECK (CAST(paid_egp_per_gram AS REAL) >= 0),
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
      .select('SELECT * FROM bags ORDER BY bought_at DESC')
      .map(_rowToBag)
      .toList(growable: false);

  /// إدخال أو تحديث ذري داخل معاملة؛ الفشل يرجع كل شيء.
  void upsert(Bag bag) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute(
        '''INSERT INTO bags (id, weight_grams, karat, paid_egp_per_gram, bought_at, note, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
           ON CONFLICT(id) DO UPDATE SET
             weight_grams = excluded.weight_grams,
             karat = excluded.karat,
             paid_egp_per_gram = excluded.paid_egp_per_gram,
             bought_at = excluded.bought_at,
             note = excluded.note,
             updated_at = excluded.updated_at''',
        [
          bag.id,
          bag.weightGrams.toString(),
          bag.karat,
          bag.paidEgpPerGram.toString(),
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
        weightGrams: Decimal.parse(row['weight_grams'] as String),
        karat: row['karat'] as int,
        paidEgpPerGram: Decimal.parse(row['paid_egp_per_gram'] as String),
        boughtAt: DateTime.parse(row['bought_at'] as String),
        note: row['note'] as String,
      );
}
