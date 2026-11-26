import 'dart:convert';

import 'package:decimal/decimal.dart';

import '../core/assets/catalog.dart';
import 'zakat_record.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// خرجة ذهب واحدة في المحفظة: وزن وعيار وسعر شراء وتاريخ (13.2).
/// الفلوس تُخزن نصًّا عشريًّا دقيقًا لا أعدادًا عائمة (مبدأ الوثيقة: التخزين والنقل والحساب).
/// سقف تقرير الزكاة JSON المضغوط بالبايت. الخادم يقيس نص jsonb المُعاد تنسيقه (قيد 64KB) وهو ≤ 1.5 ضعف المضغوط،
/// فـ40KB مضغوط ≤ 60KB < 64KB: لا يمر شيء من العميل ويفشل في الخادم.
const int kMaxZakatReportBytes = 40 * 1024;

/// حجم نص jsonb كما يعيد Postgres تنسيقه (مسافة بعد ':' وبعد ',' وأرقام numeric بلا أُس)، بالبايت.  // l10n-ok: doc comment, never rendered
/// يُستعمل لحدّ أمام قيد الخادم الذي يقيس jsonb::text، لا المضغوط. يرمي FormatException لو ليس JSON.
int pgJsonbRenderedBytes(String json) {
  int walk(Object? v) {
    if (v == null) return 4;
    if (v is bool) return v ? 4 : 5;
    // تقارير الزكاة نصوص وأعداد صحيحة صغيرة فقط (v وm). أي رقم عشري أو أُسّي أو ضخم يُرفض: لا نفترض أن عدّاد
    // Dart يطابق تمثيل Postgres numeric (أصفار لاحقة، دقة، أُس). تطابق النصوص مع Postgres غير مُثبت بقاعدة بيانات.
    if (v is int) {
      if (v.abs() > 1000000) throw const FormatException('number-too-large'); // diagnostic only: caught and swallowed by zakatReportWithinCaps; never displayed
      return v.toString().length;
    }
    if (v is double) throw const FormatException('non-integer-not-allowed'); // diagnostic only: caught and swallowed; never displayed
    if (v is String) return utf8.encode(jsonEncode(v)).length;
    if (v is List) {
      var n = 2;
      for (var i = 0; i < v.length; i++) {
        n += walk(v[i]) + (i == 0 ? 0 : 2);
      }
      return n;
    }
    if (v is Map) {
      var n = 2, i = 0;
      for (final e in v.entries) {
        n += utf8.encode(jsonEncode(e.key)).length + 2 + walk(e.value) + (i == 0 ? 0 : 2);
        i++;
      }
      return n;
    }
    throw const FormatException('unsupported-type'); // diagnostic only: caught and swallowed; never displayed
  }

  return walk(jsonDecode(json));
}

/// حدّ نص jsonb المُعاد تنسيقه لتقرير الزكاة (قيد الخادم 64KB، وهامش أمان).
const int kMaxZakatReportRenderedBytes = 60 * 1000;

/// يعيد true لو التقرير داخل الحدين: المضغوط والمُعاد تنسيقه.
bool zakatReportWithinCaps(String json) {
  if (utf8.encode(json).length > kMaxZakatReportBytes) return false;
  try {
    return pgJsonbRenderedBytes(json) <= kMaxZakatReportRenderedBytes;
  } on FormatException {
    return false;
  }
}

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
    this.assetCode,
  });

  final String id;

  /// 'GOLD' أو 'SILVER'. للهدف ذي الأصل يُشتق من الأصل؛ وللهدف القديم (بلا أصل) هو معيار الحساب.  // l10n-ok: doc comment, never rendered
  final String metal;

  /// الأصل المحدد (مثل GOLD_21). null = هدف قديم على المعدن كله بالجرامات الخالصة، ويبقى كما هو
  /// حتى يختار المستخدم أصلًا صراحةً. الهدف ذو الأصل يعدّ الجرامات الخام لحيازات هذا الأصل فقط.
  final String? assetCode;

  bool get isLegacyMetalGoal => assetCode == null;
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
  PortfolioDb._(this._db, {this.ownerId = 'local'});

  final Database _db;

  /// نطاق المالك: كل قراءة وكتابة مقيّدة به — عزل محلي بين الحسابات على نفس
  /// الجهاز. «local» للضيف، و`u:<email>` بعد الدخول الفعلي.
  final String ownerId;

  /// يفتح قاعدة الإنتاج في دليل مستندات التطبيق.
  static Future<PortfolioDb> open({String ownerId = 'local'}) async {
    final dir = await getApplicationDocumentsDirectory();
    return openAt(p.join(dir.path, 'mizan.db'), ownerId: ownerId);
  }

  /// المعرف عام عبر المالكين في المخطط الحالي: كتابة معرف يخص مالكًا آخر ترمي بدل أن
  /// تعدّل صفه أو تتجاهل صامتة. (مفتاح مركّب بالمالك يلزمه ترحيل مخطط لاحق.)
  void _guardOwner(String table, String id) {
    final r = _db.select('SELECT owner_id FROM $table WHERE id = ?', [id]);
    if (r.isNotEmpty && r.first['owner_id'] != ownerId) {
      throw StateError('id-owned-by-other-owner'); // diagnostic only: sync_engine pre-handles this with a localized message; UI catches are generic
    }
  }

  /// الاتصال الخام: للاستعادة الذرية عبر المحفظة والتنبيهات فقط.
  Database get connection => _db;

  /// ينفذ [body] في معاملة واحدة: أي استثناء يُرجع كل شيء ويُعاد رميه.
  /// الدوال الداخلية تنضم للمعاملة القائمة ولا تفتح أخرى.
  T transaction<T>(T Function() body) {
    if (!_db.autocommit) return body();
    _db.execute('BEGIN IMMEDIATE');
    try {
      final r = body();
      _db.execute('COMMIT');
      return r;
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }
  }

  /// يفتح قاعدة في مسار محدد (أو :memory: للاختبارات).
  static PortfolioDb openAt(String path, {String ownerId = 'local'}) {
    final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
    final store = PortfolioDb._(db, ownerId: ownerId);
    store._init();
    return store;
  }

  /// إصدار المخطط الحالي. كل تغيير لاحق يزيده ويضيف خطوة ترحيل في [_migrate] —
  /// لا تُعاد كتابة CREATE TABLE فوق بيانات قائمة بلا ترحيل صريح.
  static const int kSchemaVersion = 3;

  /// الترحيل بين الإصدارات بخطوات متسلسلة داخل معاملة حتى لا تبقى قاعدة بين
  /// إصدارين عند فشل منتصف الترحيل. v0 إما قاعدة جديدة (يُبنى أحدث مخطط) أو
  /// قاعدة ما قبل الترقيم بمخطط إصدار 1 (تُرحَّل). v1→v2: عمود owner_id على كل
  /// الجداول وإعادة بناء لقطات التقييم بمفتاح (مالك، يوم) للعزل بين الحسابات.
  void _migrate() {
    var v = _db.userVersion;
    if (v > kSchemaVersion) {
      throw StateError('schema-newer-than-app: $v > $kSchemaVersion'); // diagnostic only: fatal on open, for logs/support
    }
    if (v == 0) {
      final hasBags = _db
          .select("SELECT name FROM sqlite_master WHERE type='table' AND name='bags'")
          .isNotEmpty;
      if (!hasBags) {
        _db.userVersion = kSchemaVersion;
        return;
      }
      v = 1;
    }
    if (v == 1) {
      final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
      try {
        for (final t in ['bags', 'goals', 'sales']) {
          _db.execute("ALTER TABLE $t ADD COLUMN owner_id TEXT NOT NULL DEFAULT 'local'");
        }
        _db.execute('''
          CREATE TABLE valuation_snapshots_v2 (
            owner_id TEXT NOT NULL DEFAULT 'local',
            captured_day TEXT NOT NULL,
            total_egp TEXT NOT NULL CHECK (CAST(total_egp AS REAL) >= 0),
            stamp TEXT NOT NULL DEFAULT 'demo' CHECK (stamp IN ('global','local','demo')),
            PRIMARY KEY (owner_id, captured_day)
          )
        ''');
        _db.execute(
            "INSERT INTO valuation_snapshots_v2 (owner_id, captured_day, total_egp, stamp) SELECT 'local', captured_day, total_egp, stamp FROM valuation_snapshots");
        _db.execute('DROP TABLE valuation_snapshots');
        _db.execute('ALTER TABLE valuation_snapshots_v2 RENAME TO valuation_snapshots');
        _db.userVersion = 2;
        if (ownTx) _db.execute('COMMIT');
      } catch (_) {
        if (ownTx) _db.execute('ROLLBACK');
        rethrow;
      }
    }

    if (v == 2) {
      // v2→v3: أصل اختياري للهدف. الأهداف القديمة تبقى بلا أصل (معيارها القديم) ولا تُعاد تفسيرها.
      final ownTx = _db.autocommit;
      if (ownTx) _db.execute('BEGIN IMMEDIATE');
      try {
        final hasGoals = _db.select("SELECT 1 FROM sqlite_master WHERE type='table' AND name='goals'").isNotEmpty;
        if (hasGoals) {
          _db.execute(
              "ALTER TABLE goals ADD COLUMN asset_code TEXT CHECK (asset_code IS NULL OR asset_code IN ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800'))");
        }
        _db.userVersion = 3;
        if (ownTx) _db.execute('COMMIT');
      } catch (_) {
        if (ownTx) _db.execute('ROLLBACK');
        rethrow;
      }
    }
  }

  void _init() {
    _migrate();
    _db
      ..execute('PRAGMA journal_mode=WAL')
      ..execute('PRAGMA foreign_keys=ON')
      ..execute('''
        CREATE TABLE IF NOT EXISTS bags (
          id TEXT PRIMARY KEY,
          owner_id TEXT NOT NULL DEFAULT 'local',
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
          owner_id TEXT NOT NULL DEFAULT 'local',
          metal TEXT NOT NULL CHECK (metal IN ('GOLD','SILVER')),
          target_grams TEXT NOT NULL CHECK (CAST(target_grams AS REAL) > 0),
          name TEXT NOT NULL DEFAULT '',
          asset_code TEXT CHECK (asset_code IS NULL OR asset_code IN ('GOLD_24','GOLD_22','GOLD_21','GOLD_18','GOLD_14','SILVER_999','SILVER_925','SILVER_800')),
          created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
          updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
        )
      ''')
      ..execute('''
        CREATE TABLE IF NOT EXISTS sales (
          id TEXT PRIMARY KEY,
          owner_id TEXT NOT NULL DEFAULT 'local',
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
        CREATE TABLE IF NOT EXISTS zakat_records (
          id TEXT PRIMARY KEY,
          owner_id TEXT NOT NULL DEFAULT 'local',
          saved_at TEXT NOT NULL,
          due_text TEXT NOT NULL,
          reached INTEGER NOT NULL CHECK (reached IN (0,1)),
          report_json TEXT NOT NULL
        )
      ''')
      ..execute('CREATE INDEX IF NOT EXISTS idx_zakat_records_owner ON zakat_records (owner_id, saved_at)')
      ..execute('''
        CREATE TABLE IF NOT EXISTS valuation_snapshots (
          owner_id TEXT NOT NULL DEFAULT 'local',
          captured_day TEXT NOT NULL,
          total_egp TEXT NOT NULL CHECK (CAST(total_egp AS REAL) >= 0),
          stamp TEXT NOT NULL DEFAULT 'demo' CHECK (stamp IN ('global','local','demo')),
          PRIMARY KEY (owner_id, captured_day)
        )
      ''');
  }

  /// سجلات الزكاة المحفوظة للمالك الحالي فقط، الأحدث أولًا.
  List<ZakatRecord> loadZakatRecords() => _db
      .select('SELECT * FROM zakat_records WHERE owner_id = ? ORDER BY saved_at DESC, rowid DESC', [ownerId])
      .map((r) => ZakatRecord(
            id: r['id'] as String,
            savedAt: DateTime.parse(r['saved_at'] as String),
            dueText: r['due_text'] as String,
            reached: (r['reached'] as int) == 1,
            reportJson: r['report_json'] as String,
          ))
      .toList(growable: false);

  /// يحفظ سجلًا جديدًا. المعرف المستخدم عند مالك آخر يرمي، والسجل الموجود لا يُستبدل.
  void insertZakatRecord(ZakatRecord rec) {
    if (!zakatReportWithinCaps(rec.reportJson) || rec.dueText.length > 500) {
      throw StateError('zakat-record-over-limit'); // diagnostic only: callers catch generically with localized text
    }
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      final exists = _db.select('SELECT 1 FROM zakat_records WHERE id = ?', [rec.id]);
      if (exists.isNotEmpty) {
        _guardOwner('zakat_records', rec.id);
        throw StateError('record-already-saved'); // diagnostic only: callers catch generically with localized text
      }
      _db.execute(
        'INSERT INTO zakat_records (id, owner_id, saved_at, due_text, reached, report_json) VALUES (?, ?, ?, ?, ?, ?)',
        [rec.id, ownerId, rec.savedAt.toUtc().toIso8601String(), rec.dueText, rec.reached ? 1 : 0, rec.reportJson],
      );
      if (ownTx) _db.execute('COMMIT');
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  void removeAllZakatRecords() {
    _db.execute('DELETE FROM zakat_records WHERE owner_id = ?', [ownerId]);
  }

  bool removeZakatRecord(String id) {
    _db.execute('DELETE FROM zakat_records WHERE id = ? AND owner_id = ?', [id, ownerId]);
    return _db.updatedRows > 0;
  }

  List<Bag> loadAll() => _db
      .select('SELECT * FROM bags WHERE owner_id = ? ORDER BY bought_at DESC, rowid DESC', [ownerId])
      .map(_rowToBag)
      .toList(growable: false);

  /// إدخال أو تحديث ذري داخل معاملة؛ الفشل يرجع كل شيء.
  void upsert(Bag bag) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      _guardOwner('bags', bag.id);
      _db.execute(
        '''INSERT INTO bags (id, owner_id, asset_code, weight_grams, paid_egp_per_gram, making_paid_egp, bought_at, note, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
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
          ownerId,
          bag.assetCode,
          bag.weightGrams.toString(),
          bag.paidEgpPerGram.toString(),
          bag.makingPaidEgp.toString(),
          bag.boughtAt.toUtc().toIso8601String(),
          bag.note,
        ],
      );
      if (ownTx) _db.execute('COMMIT');
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  bool remove(String id) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute('DELETE FROM bags WHERE id = ? AND owner_id = ?', [id, ownerId]);
      final changed = _db.updatedRows > 0;
      if (ownTx) _db.execute('COMMIT');
      return changed;
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // — الأهداف (19.3) —

  List<Goal> loadGoals() => _db
      .select('SELECT * FROM goals WHERE owner_id = ? ORDER BY rowid', [ownerId])
      .map((r) => Goal(
            id: r['id'] as String,
            metal: r['metal'] as String,
            targetGrams: Decimal.parse(r['target_grams'] as String),
            name: r['name'] as String,
            assetCode: r['asset_code'] as String?,
          ))
      .toList(growable: false);

  void upsertGoal(Goal goal) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      _guardOwner('goals', goal.id);
      final code = goal.assetCode;
      if (code != null && (kAssetByCode[code] == null || (kAssetByCode[code]!.kind == AssetKind.goldGram) != (goal.metal == 'GOLD'))) {
        throw ArgumentError('goal-asset-metal-mismatch'); // diagnostic only: callers catch generically with localized text
      }
      _db.execute(
        '''INSERT INTO goals (id, owner_id, metal, target_grams, name, asset_code, updated_at)
           VALUES (?, ?, ?, ?, ?, ?, strftime('%Y-%m-%dT%H:%M:%fZ','now'))
           ON CONFLICT(id) DO UPDATE SET
             metal = excluded.metal,
             target_grams = excluded.target_grams,
             name = excluded.name,
             asset_code = excluded.asset_code,
             updated_at = excluded.updated_at''',
        [goal.id, ownerId, goal.metal, goal.targetGrams.toString(), goal.name, code],
      );
      if (ownTx) _db.execute('COMMIT');
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  bool removeGoal(String id) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      _db.execute('DELETE FROM goals WHERE id = ? AND owner_id = ?', [id, ownerId]);
      final changed = _db.updatedRows > 0;
      if (ownTx) _db.execute('COMMIT');
      return changed;
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
      rethrow;
    }
  }

  // — عمليات البيع (19.7) —

  List<Sale> loadSales() => _db
      .select('SELECT * FROM sales WHERE owner_id = ? ORDER BY sold_at DESC, rowid DESC', [ownerId])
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

  /// إدراج سجل بيع كما هو من نسخة احتياطية دون المساس بالقطع (الاستعادة لا تعيد حساب شيء).
  /// يتجاهل المعرف الموجود. يرجع true إن أُدرج.
  bool restoreSale(Sale sale) {
    _guardOwner('sales', sale.id);
    _db.execute(
      '''INSERT OR IGNORE INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
      [
        sale.id,
        ownerId,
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
    return _db.updatedRows > 0;
  }

  /// حذف كل المبيعات (للاستعادة بالاستبدال فقط).
  void removeAllSales() => _db.execute('DELETE FROM sales WHERE owner_id = ?', [ownerId]);

  /// تسجيل بيع ذري: يُدخل العملية ويحدّث وزن القطعة أو يحذفها عند البيع الكلي،
  /// في معاملة واحدة — لا يُسجَّل بيع بلا أثره على القطعة ولا العكس.
  void applySale(Sale sale, {Decimal? remainingGrams, Bag? expectedBag}) {
    final ownTx = _db.autocommit;
    if (ownTx) _db.execute('BEGIN IMMEDIATE');
    try {
      _guardOwner('sales', sale.id);
      // منع البيع الفائت من لقطة قديمة: الحساب (أساس التكلفة والباقي) مبني على وزن
      // وسعر ومصنعية اللقطة، فأي فرق عن القطعة الحالية — وزن أو تكلفة أو مصنعية —
      // يعني أن الأرقام المخزنة لا تعكس الواقع. نرفض ونرجع المعاملة كلها.
      // الاستعلام مقيَّد بـ owner_id النشط في هذه المعاملة، ويقرأ الحقول الطازجة من القرص.
      if (expectedBag != null) {
        final cur = _db.select(
            'SELECT weight_grams, paid_egp_per_gram, making_paid_egp, asset_code FROM bags WHERE id = ? AND owner_id = ?',
            [sale.bagId, ownerId]);
        bool stale = cur.isEmpty;
        if (!stale) {
          final r = cur.first;
          stale = Decimal.parse(r['weight_grams'] as String).compareTo(expectedBag.weightGrams) != 0 ||
              Decimal.parse(r['paid_egp_per_gram'] as String).compareTo(expectedBag.paidEgpPerGram) != 0 ||
              Decimal.parse(r['making_paid_egp'] as String).compareTo(expectedBag.makingPaidEgp) != 0 ||
              (r['asset_code'] as String) != expectedBag.assetCode;
        }
        if (stale) {
          throw StateError('sale-stale-bag'); // diagnostic only: caller shows generic localized save failure
        }
      }
      _db.execute(
        '''INSERT INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
        [
          sale.id,
          ownerId,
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
        _db.execute('DELETE FROM bags WHERE id = ? AND owner_id = ?', [sale.bagId, ownerId]);
      } else {
        _db.execute(
          "UPDATE bags SET weight_grams = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ? AND owner_id = ?",
          [remainingGrams.toString(), sale.bagId, ownerId],
        );
      }
      if (ownTx) _db.execute('COMMIT');
    } catch (_) {
      if (ownTx) _db.execute('ROLLBACK');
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
      '''INSERT INTO valuation_snapshots (owner_id, captured_day, total_egp, stamp) VALUES (?, ?, ?, ?)
         ON CONFLICT(owner_id, captured_day) DO UPDATE SET total_egp = excluded.total_egp, stamp = excluded.stamp''',
      [ownerId, day, totalEgp.toString(), stamp],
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
      'SELECT captured_day, total_egp FROM valuation_snapshots WHERE owner_id = ? AND captured_day <= ? AND stamp = ? ORDER BY captured_day LIMIT 1',
      [ownerId, cutoff, stamp],
    );
    if (rows.isEmpty) return null;
    return (day: rows.first['captured_day'] as String, totalEgp: Decimal.parse(rows.first['total_egp'] as String));
  }

  int get count =>
      _db.select('SELECT COUNT(*) AS c FROM bags WHERE owner_id = ?', [ownerId]).first['c'] as int;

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
