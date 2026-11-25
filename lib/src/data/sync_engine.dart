import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:sqlite3/sqlite3.dart';

import '../core/ui_lang.dart';

/// صف بعيد كما يرجعه الخادم، مع نسخته (rev) التي يحددها الخادم وحده.
class RemoteRow {
  RemoteRow(this.rev, this.data);
  final int rev;
  final Map<String, Object?> data;
}

/// لقطة واحدة متسقة من الخادم: كل جدول + شواهد الحذف الدائمة. `complete` يجب أن تكون true
/// وإلا تُرفض اللقطة كاملة (غياب صف في لقطة ناقصة ليس حذفًا).
class RemoteSnapshot {
  RemoteSnapshot({required this.rows, required this.tombstones, this.complete = true});

  /// جدول ← معرف ← صف.
  final Map<String, Map<String, RemoteRow>> rows;

  /// جدول ← معرف ← rev الحذف.
  final Map<String, Map<String, int>> tombstones;
  final bool complete;
}

enum PushOpKind { insert, update, delete }

class PushOp {
  PushOp(this.table, this.kind, this.id, {this.baseRev, this.row});
  final String table;
  final PushOpKind kind;
  final String id;

  /// نسخة الخادم التي بنينا عليها (مقارنة وتبديل ذرّي في الخادم؛ لا ساعات).
  final int? baseRev;
  final Map<String, Object?>? row;

  /// الشكل المرسل فعليًّا إلى الخادم (مصدر وحيد للحجم والإرسال).
  Map<String, Object?> toWire() => {
        'tbl': table,
        'op': kind.name,
        'id': id,
        if (baseRev != null) 'base_rev': baseRev,
        if (row != null) 'row': row,
      };

  /// حجم JSON المرسل بالبايت (UTF-8).
  int get wireBytes => utf8.encode(jsonEncode(toWire())).length;
}

class PushResult {
  PushResult.ok(this.revs) : conflicts = const [];
  PushResult.conflict(this.conflicts) : revs = const {};

  bool get ok => conflicts.isEmpty;

  /// 'جدول/معرف' ← rev الجديد.  // l10n-ok: doc comment, never rendered
  final Map<String, int> revs;
  final List<String> conflicts;
}

/// واجهة المخزن البعيد. الحزمة تُطبَّق كلها أو لا شيء منها (ذرّية)، فالبيع وتعديل الكيس معًا.
abstract class RemoteStore {
  Future<RemoteSnapshot> pull();
  Future<PushResult> push(List<PushOp> ops);
}

enum _K { text, dec, ts, intv, boolean, json }

class _Table {
  const _Table(this.name, this.cols, {required this.mutable});
  final String name;
  final Map<String, _K> cols;

  /// قابل للتعديل (له updated_at ويُحسم تعارضه) أو للقراءة فقط بعد الإنشاء.
  final bool mutable;
}

const _tables = <_Table>[
  _Table(
    'bags',
    {
      'asset_code': _K.text,
      'weight_grams': _K.dec,
      'paid_egp_per_gram': _K.dec,
      'making_paid_egp': _K.dec,
      'bought_at': _K.ts,
      'note': _K.text,
      'created_at': _K.ts,
      'updated_at': _K.ts,
    },
    mutable: true,
  ),
  _Table(
    'goals',
    {
      'metal': _K.text,
      'asset_code': _K.text,
      'target_grams': _K.dec,
      'name': _K.text,
      'created_at': _K.ts,
      'updated_at': _K.ts,
    },
    mutable: true,
  ),
  _Table(
    'alerts',
    {
      'asset_code': _K.text,
      'kind': _K.text,
      'direction': _K.text,
      'threshold_egp': _K.dec,
      'change_pct': _K.dec,
      'basis': _K.text,
      'cooldown_min': _K.intv,
      'active': _K.boolean,
      'last_triggered_at': _K.ts,
      'created_at': _K.ts,
      'updated_at': _K.ts,
    },
    mutable: true,
  ),
  _Table(
    'sales',
    {
      'bag_id': _K.text,
      'asset_code': _K.text,
      'sold_grams': _K.dec,
      'gross_egp': _K.dec,
      'fees_egp': _K.dec,
      'cost_basis_egp': _K.dec,
      'realized_profit_egp': _K.dec,
      'sold_at': _K.ts,
      'created_at': _K.ts,
    },
    mutable: false,
  ),
  _Table(
    'zakat_records',
    {
      'saved_at': _K.ts,
      'due_text': _K.text,
      'reached': _K.boolean,
      'report_json': _K.json,
    },
    mutable: false,
  ),
];

/// يحذف الأصفار اليمينى من عدد عشري نصي ('10.500000' → '10.5') ليتطابق التمثيل المحلي والبعيد.
String normalizeDecimalText(String s) {
  final d = Decimal.parse(s);
  var t = d.toString();
  if (t.contains('.')) {
    t = t.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return t;
}

String normalizeTimestamp(String s) => DateTime.parse(s).toUtc().toIso8601String();


Object? _sortJson(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => k.toString()).toList()..sort();
    return {for (final k in keys) k: _sortJson(v[k])};
  }
  if (v is List) return [for (final e in v) _sortJson(e)];
  return v;
}

class SyncReport {
  int pushed = 0;
  int pulledNew = 0;
  int pulledUpdated = 0;
  int deletedRemote = 0;
  int deletedLocal = 0;

  /// تعارضات حسمها الخادم (ما اعتمده الخادم فاز) وحُفظت نسخة الخاسر محليًّا في sync_conflicts.
  int conflicts = 0;
  final List<String> failures = [];

  /// تشخيص داخلي فقط (نوع الاستثناء، بلا نص خام)؛ لا يُعرض للمستخدم.
  final List<String> diagnostics = [];

  /// عناصر معزولة لتجاوزها حدود الحجم: لم تُرفع وبقيت على الجهاز كما هي (للعرض في شاشة الحساب).
  final List<String> quarantined = [];
  bool get ok => failures.isEmpty && quarantined.isEmpty;
}

/// أقصى عدد عمليات في دفعة واحدة عند الخادم (تحت سقف الخادم 500).
const int kMaxChangesPerPush = 200;

/// سقف حجم الحزمة بالبايت المضغوطة: 512KB × 1.5 (إعادة تنسيق jsonb) = 768KB < حد الخادم 1MB.
const int kMaxPushBytes = 512 * 1024;

/// سقف التغيير الواحد بالبايت. الخادم يقيس نص jsonb بعد إعادة التنسيق (فاصلة+مسافة، نقطتان+مسافة) وهو
/// لا يزيد عن 1.5 ضعف الشكل المضغوط، فـ64KB مضغوط ≤ 96KB مُعاد التنسيق < حد الخادم 128KB.
const int kMaxChangeBytes = 64 * 1024;

class PushPlan {
  PushPlan(this.chunks, this.quarantined);
  final List<List<_Planned>> chunks;

  /// عمليات (أو وحدات بيع+كيس) أكبر من الحدود: تُستبعد من الرفع ولا تُلغي مزامنة الباقي،
  /// وتبقى غير متزامنة ويُبلَّغ عنها في كل مرة.
  final List<String> quarantined;
}

/// مفتاح وحدة الدفع الذرّية: بيع + كيسه (نفس bag_id، غير الحذف)؛ null لعملية مستقلة.
String? _unitKey(_Planned p) {
  if (p.op.kind == PushOpKind.delete) return null;
  if (p.op.table == 'bags') return 'bag:${p.op.id}';
  if (p.op.table == 'sales') {
    final b = p.op.row?['bag_id'];
    return b == null ? null : 'bag:$b';
  }
  return null;
}

/// اسم مقروء لوحدة معزولة: النوع + أول 6 من المعرف (لا نعرض بيانات المستخدم نفسها).
String _unitLabel(String key) {
  final i = key.indexOf(':');
  final kind = key.substring(0, i);
  final id = key.substring(i + 1);
  final short = id.length > 6 ? id.substring(0, 6) : id;
  final name = switch (kind) {
    'bag' => tr('قطعة ومبيعاتها', 'Piece and its sales'),
    'sales' => tr('عملية بيع', 'Sale'),
    'bags' => tr('قطعة', 'Piece'),
    'goals' => tr('هدف', 'Goal'),
    'alerts' => tr('تنبيه', 'Alert'),
    'zakat_records' => tr('سجل زكاة', 'Zakat record'),
    _ => kind,
  };
  return '$name ($short…)';
}

/// يقسم جزءًا إلى وحدات ذرّية (بيع+كيس معًا، وكل عملية أخرى وحدها) بترتيبها.
List<List<_Planned>> _unitsOf(List<_Planned> chunk) {
  final out = <List<_Planned>>[];
  final byKey = <String, List<_Planned>>{};
  for (final p in chunk) {
    final k = _unitKey(p);
    if (k == null) {
      out.add([p]);
    } else if (byKey.containsKey(k)) {
      byKey[k]!.add(p);
    } else {
      final l = [p];
      byKey[k] = l;
      out.add(l);
    }
  }
  return out;
}

/// ملاحظة اتساق: كل جزء ذرّي في الخادم، لكن الأجزاء المتتالية ليست ذرّية معًا؛ جهاز آخر قد يرى أجزاءً مثبتة
/// دون الباقي لحظيًّا (رؤية جزئية بين الوحدات). الثابت الوحيد المفترض أن البيع والكيس المرتبط (bag_id) يُدفعان
/// معًا في جزء واحد؛ لا علاقات أخرى بين الجداول يعتمد عليها الرفع (أهداف وتنبيهات وزكاة مستقلة).
/// تخطيط الدفع: وحدة = بيع + كيسه (نفس bag_id، غير الحذف). تُجمَّع الوحدات في أجزاء بالعدد والبايت معًا.
/// وحدة أو تغيير فوق الحدود يُعزل (quarantine) بدل أن يوقف المزامنة كلها.
PushPlan planPushChunks(List<_Planned> batch,
    {int max = kMaxChangesPerPush, int hardMax = 500, int maxBytes = kMaxPushBytes, int maxChangeBytes = kMaxChangeBytes}) {
  String? unitOf(_Planned p) => _unitKey(p);

  final bytes = <_Planned, int>{for (final p in batch) p: p.op.wireBytes};
  final unitMembers = <String, List<_Planned>>{};
  for (final p in batch) {
    final u = unitOf(p);
    if (u != null) (unitMembers[u] ??= []).add(p);
  }
  String label(String key) => _unitLabel(key);

  final quarantined = <String>[];
  final bad = <_Planned>{};
  void quarantine(String what, Iterable<_Planned> ps) {
    final l = label(what);
    if (!quarantined.contains(l)) quarantined.add(l);
    bad.addAll(ps);
  }

  for (final e in unitMembers.entries) {
    final total = e.value.fold<int>(0, (a, p) => a + bytes[p]!);
    if (e.value.length > hardMax || total > maxBytes || e.value.any((p) => bytes[p]! > maxChangeBytes)) {
      quarantine(e.key, e.value);
    }
  }
  for (final p in batch) {
    if (bad.contains(p)) continue;
    if (bytes[p]! > maxChangeBytes) quarantine('${p.op.table}:${p.op.id}', [p]);
  }

  final chunks = <List<_Planned>>[];
  var cur = <_Planned>[];
  var curBytes = 0;
  final done = <_Planned>{};
  for (final p in batch) {
    if (bad.contains(p) || done.contains(p)) continue;
    final u = unitOf(p);
    final members = (u == null || unitMembers[u]!.length == 1) ? [p] : unitMembers[u]!;
    final mb = members.fold<int>(0, (a, q) => a + bytes[q]!);
    if (cur.isNotEmpty && (cur.length + members.length > max || curBytes + mb > maxBytes)) {
      chunks.add(cur);
      cur = <_Planned>[];
      curBytes = 0;
    }
    cur.addAll(members);
    curBytes += mb;
    done.addAll(members);
  }
  if (cur.isNotEmpty) chunks.add(cur);
  return PushPlan(chunks, quarantined);
}

enum _ChunkResult { ok, conflict, fatal }

class _Planned {
  _Planned(this.op, this.content);
  final PushOp op;

  /// لقطة المحتوى وقت بناء العملية؛ تعديل لاحق يبقى «غير متزامن» ويُدفع في الجولة التالية.
  final String? content;
}

class _Reconciler {
  _Reconciler(this.engine, this.snap, this.rep);
  final SyncEngine engine;
  final RemoteSnapshot snap;
  final SyncReport rep;
  final List<_Planned> planned = [];

  /// أكياس خسر تعديلها المحلي أمام الخادم: أي بيع محلي لم يُرفع بعد عليها يُتراجع عنه (لا عدّ مزدوج).
  final Set<String> lostBags = {};

  /// أكياس عليها بيع محلي لم يصل الخادم بعد (لا لقطة له ولا صف بعدُ على الخادم).
  Set<String>? _pendingSaleBags;
  Set<String> pendingSaleBags(_Table sales) {
    return _pendingSaleBags ??= () {
      final remoteSales = snap.rows['sales'] ?? const <String, RemoteRow>{};
      final state = engine._stateRows(sales);
      return {
        for (final e in engine._localRows(sales).entries)
          if (!state.containsKey(e.key) && !remoteSales.containsKey(e.key)) '${e.value['bag_id']}',
      };
    }();
  }
}

/// مزامنة المحلي أولًا مع الخادم لمالك مسجَّل واحد، بلا أي مقارنة ساعات.
///
/// - الخادم يعطي كل صف رقم نسخة (`rev`) يتغير عند كل كتابة، ويسجل شواهد حذف دائمة.
/// - الصف «متسخ» محليًّا إن اختلف محتواه عن لقطته عند آخر مزامنة (لا بـ updated_at).
/// - غياب صف في الخادم بلا شاهد حذف ليس حذفًا أبدًا: يُعاد رفع المحلي. فقط شاهد الحذف الصريح يحذف محليًّا.
/// - التعديل والحذف مشروطان بنسخة الخادم (مقارنة وتبديل في الخادم). عند التعارض يفوز ما اعتمده الخادم،
///   وتُحفظ نسخة الخاسر في `sync_conflicts` ويُعدّ التعارض للمستخدم.
/// - كل التغييرات المعلقة تُدفع في حزمة واحدة ذرّية: بيع وتعديل كيسه يثبتان معًا أو لا يثبتان.
///   انقطاع الرفع لا يترك نصفًا؛ وإن ثبتت الحزمة وضاع الرد، تعرّفها الجولة التالية بمطابقة المحتوى.
/// - المبيعات وسجلات الزكاة لقطات: تُدرج مرة ولا تُعدَّل في أي اتجاه.
/// - «local» (الضيف) مرفوض: لا يُرسل شيء قبل تسجيل الدخول.
class SyncEngine {
  final int _chunkSize;
  SyncEngine({required Database db, required this.ownerId, required RemoteStore remote, int pushChunkSize = kMaxChangesPerPush})
      : _db = db,
        _chunkSize = pushChunkSize,
        // ignore: prefer_initializing_formals
        _remote = remote {
    if (!ownerId.startsWith('u:')) {
      throw ArgumentError('sync-requires-signed-in-account'); // diagnostic only: constructor guard, developer error
    }
    ensureSchema(db);
  }

  final Database _db;
  final String ownerId;
  final RemoteStore _remote;

  /// يُنشئ جداول المزامنة والمشغّلات إن لم تكن موجودة (آمن للتكرار، لا يمس الجداول الأصلية).
  static void ensureSchema(Database db) {
    db.execute('DROP TABLE IF EXISTS sync_row');
    db.execute('''
      CREATE TABLE IF NOT EXISTS sync_state (
        owner_id TEXT NOT NULL,
        tbl TEXT NOT NULL,
        row_id TEXT NOT NULL,
        content TEXT NOT NULL,
        remote_rev INTEGER NOT NULL,
        PRIMARY KEY (owner_id, tbl, row_id)
      )''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS sync_tombstones (
        owner_id TEXT NOT NULL,
        tbl TEXT NOT NULL,
        row_id TEXT NOT NULL,
        deleted_at TEXT NOT NULL,
        PRIMARY KEY (owner_id, tbl, row_id)
      )''');
    db.execute('''
      CREATE TABLE IF NOT EXISTS sync_conflicts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        owner_id TEXT NOT NULL,
        tbl TEXT NOT NULL,
        row_id TEXT NOT NULL,
        kind TEXT NOT NULL,
        local_json TEXT,
        remote_json TEXT,
        at TEXT NOT NULL,
        seen INTEGER NOT NULL DEFAULT 0,
        resolution TEXT
      )''');
    for (final t in _tables) {
      final exists = db.select("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", [t.name]).isNotEmpty;
      if (!exists) continue;
      db.execute('DROP TRIGGER IF EXISTS sync_del_${t.name}');
      db.execute('''
        CREATE TRIGGER sync_del_${t.name} AFTER DELETE ON ${t.name}
        WHEN old.owner_id LIKE 'u:%' AND EXISTS (SELECT 1 FROM sync_state WHERE owner_id = old.owner_id AND tbl = '${t.name}' AND row_id = old.id)
        BEGIN
          INSERT OR REPLACE INTO sync_tombstones (owner_id, tbl, row_id, deleted_at)
          VALUES (old.owner_id, '${t.name}', old.id, strftime('%Y-%m-%dT%H:%M:%fZ','now'));
        END''');
      db.execute('''
        CREATE TRIGGER IF NOT EXISTS sync_ins_${t.name} AFTER INSERT ON ${t.name}
        BEGIN
          DELETE FROM sync_tombstones WHERE owner_id = new.owner_id AND tbl = '${t.name}' AND row_id = new.id;
        END''');
    }
  }

  /// عدد التعارضات التي لم يرها المستخدم بعد (للعرض في الواجهة).
  static int unseenConflicts(Database db, String ownerId) {
    final exists = db.select("SELECT 1 FROM sqlite_master WHERE type='table' AND name='sync_conflicts'").isNotEmpty;
    if (!exists) return 0;
    return db.select('SELECT COUNT(*) c FROM sync_conflicts WHERE owner_id = ? AND seen = 0', [ownerId]).first['c'] as int;
  }

  /// كل التعارضات المحفوظة (الأحدث أولًا). الأصول لا تُحذف أبدًا: المراجعة تعلّم فقط.
  static List<SavedConflict> listConflicts(Database db, String ownerId) {
    final exists = db.select("SELECT 1 FROM sqlite_master WHERE type='table' AND name='sync_conflicts'").isNotEmpty;
    if (!exists) return const [];
    return [
      for (final r in db.select('SELECT * FROM sync_conflicts WHERE owner_id = ? ORDER BY id DESC', [ownerId]))
        SavedConflict(
          id: r['id'] as int,
          table: r['tbl'] as String,
          rowId: r['row_id'] as String,
          kind: r['kind'] as String,
          local: r['local_json'] == null ? null : Map<String, Object?>.from(jsonDecode(r['local_json'] as String) as Map),
          remote: r['remote_json'] == null ? null : Map<String, Object?>.from(jsonDecode(r['remote_json'] as String) as Map),
          at: DateTime.parse(r['at'] as String),
          seen: (r['seen'] as int) == 1,
          resolution: r['resolution'] as String?,
        ),
    ];
  }

  /// مراجعة بلا تغيير في البيانات: تعلّم التعارض «تمت مراجعته» والنسخة الأصلية تبقى.
  static void markConflictReviewed(Database db, String ownerId, int id) => db.execute(
      "UPDATE sync_conflicts SET seen = 1, resolution = CASE WHEN kind = 'sale-rolled-back' THEN resolution ELSE COALESCE(resolution, 'kept-server') END WHERE owner_id = ? AND id = ?",
      [ownerId, id]);

  /// يعيد نسخة المستخدم المحلية الخاسرة كتعديل جديد عادي (يُرفع بشرط نسخة الخادم الحالية في المزامنة التالية).
  /// لا يُعاد بيع تم التراجع عنه أبدًا: البيع يحتاج إدخالًا يدويًّا يطابق رصيد الكيس الحالي.
  /// يعيد false إن لم يكن هناك ما يُستعاد.
  static bool restoreLocalVersion(Database db, String ownerId, int conflictId) {
    final rows = db.select('SELECT * FROM sync_conflicts WHERE owner_id = ? AND id = ?', [ownerId, conflictId]);
    if (rows.isEmpty) return false;
    final c = rows.first;
    final kind = c['kind'] as String;
    if (c['local_json'] == null || kind == 'sale-rolled-back' || kind == 'snapshot-differs') return false;
    final t = _tables.firstWhere((x) => x.name == c['tbl']);
    if (!t.mutable) return false;
    final local = Map<String, Object?>.from(jsonDecode(c['local_json'] as String) as Map);
    final id = c['row_id'] as String;
    final other = db.select('SELECT owner_id FROM ${t.name} WHERE id = ?', [id]);
    if (other.isNotEmpty && other.first['owner_id'] != ownerId) return false;
    final tmp = SyncEngine._forRestore(db, ownerId);
    final vals = tmp._fromRemote(t, local);
    final cols = ['id', 'owner_id', ...vals.keys];
    final args = [id, ownerId, ...vals.values];
    final sets = vals.keys.map((k) => '$k = excluded.$k').join(', ');
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        'INSERT INTO ${t.name} (${cols.join(',')}) VALUES (${List.filled(cols.length, '?').join(',')}) '
        'ON CONFLICT(id) DO UPDATE SET $sets, updated_at = strftime(\'%Y-%m-%dT%H:%M:%fZ\',\'now\')',
        args,
      );
      db.execute("UPDATE sync_conflicts SET seen = 1, resolution = 'restored-local' WHERE id = ?", [conflictId]);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return true;
  }

  /// فحص إمكانية إعادة تسجيل بيع تم التراجع عنه، بلا أي تعديل في البيانات.
  static SaleRecovery checkSaleRecovery(Database db, String ownerId, int conflictId) =>
      _saleRecovery(db, ownerId, conflictId).$1;

  static (SaleRecovery, Map<String, Object?>?) _saleRecovery(Database db, String ownerId, int conflictId) {
    final rows = db.select('SELECT * FROM sync_conflicts WHERE owner_id = ? AND id = ?', [ownerId, conflictId]);
    if (rows.isEmpty) return (const SaleRecovery(SaleRecoveryStatus.notRecoverable), null);
    final c = rows.first;
    final res = c['resolution'] as String?;
    if (c['kind'] != 'sale-rolled-back' || c['local_json'] == null) {
      return (const SaleRecovery(SaleRecoveryStatus.notRecoverable), null);
    }
    if (res == 'sale-re-recorded') return (const SaleRecovery(SaleRecoveryStatus.alreadyRecorded), null);
    if (res == 'sale-declared-duplicate') return (const SaleRecovery(SaleRecoveryStatus.notRecoverable), null);
    final sale = Map<String, Object?>.from(jsonDecode(c['local_json'] as String) as Map);
    final id = sale['id'] as String;
    // نفس المعرّف موجود في الدفتر: سُجّل بالفعل، لا يُدرج ثانية.
    if (db.select('SELECT 1 FROM sales WHERE id = ?', [id]).isNotEmpty) {
      return (const SaleRecovery(SaleRecoveryStatus.alreadyRecorded), sale);
    }
    final bag = db.select('SELECT asset_code, weight_grams FROM bags WHERE owner_id = ? AND id = ?', [ownerId, sale['bag_id']]);
    if (bag.isEmpty) return (const SaleRecovery(SaleRecoveryStatus.bagMissing), sale);
    final weight = Decimal.parse('${bag.first['weight_grams']}');
    final sold = Decimal.parse('${sale['sold_grams']}');
    if (bag.first['asset_code'] != sale['asset_code'] || sold > weight) {
      return (SaleRecovery(SaleRecoveryStatus.insufficientBalance, bagWeight: weight, soldGrams: sold), sale);
    }
    // بيع بنفس البيانات (الكيس والجرامات والإجمالي والتاريخ) بمعرّف آخر: قد يكون إدخالًا مكررًا لا بيعًا ثانيًا.
    final soldAt = DateTime.parse('${sale['sold_at']}').toUtc().toIso8601String();
    final dup = db.select(
      'SELECT id, sold_grams, gross_egp FROM sales WHERE owner_id = ? AND bag_id = ? AND sold_at = ?',
      [ownerId, sale['bag_id'], soldAt],
    ).where((r) =>
        Decimal.parse('${r['sold_grams']}') == sold &&
        Decimal.parse('${r['gross_egp']}') == Decimal.parse('${sale['gross_egp']}'));
    if (dup.isNotEmpty) {
      return (SaleRecovery(SaleRecoveryStatus.possibleDuplicate, bagWeight: weight, soldGrams: sold), sale);
    }
    return (SaleRecovery(SaleRecoveryStatus.ok, bagWeight: weight, soldGrams: sold), sale);
  }

  /// يعيد تسجيل البيع المتراجَع عنه بمعرّفه وبياناته الأصلية (بلا إعادة كتابة تاريخ أو مبالغ)
  /// بعد تأكيد المستخدم، ويخصم جراماته من رصيد الكيس الحالي في معاملة واحدة.
  /// لا يعدّل شيئًا إن تعذّر (كيس مفقود/رصيد ناقص/مكرر محتمل بلا [confirmDistinct]).
  static SaleRecovery recordRolledBackSale(Database db, String ownerId, int conflictId, {bool confirmDistinct = false}) {
    final (check, sale) = _saleRecovery(db, ownerId, conflictId);
    if (check.status == SaleRecoveryStatus.possibleDuplicate && !confirmDistinct) return check;
    if (check.status != SaleRecoveryStatus.ok && check.status != SaleRecoveryStatus.possibleDuplicate) return check;
    final s = sale!;
    final remaining = check.bagWeight! - check.soldGrams!;
    db.execute('BEGIN IMMEDIATE');
    try {
      db.execute(
        '''INSERT INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
        [
          s['id'],
          ownerId,
          s['bag_id'],
          s['asset_code'],
          '${s['sold_grams']}',
          '${s['gross_egp']}',
          '${s['fees_egp'] ?? '0'}',
          '${s['cost_basis_egp']}',
          '${s['realized_profit_egp']}',
          DateTime.parse('${s['sold_at']}').toUtc().toIso8601String(),
        ],
      );
      if (remaining > Decimal.zero) {
        db.execute(
          "UPDATE bags SET weight_grams = ?, updated_at = strftime('%Y-%m-%dT%H:%M:%fZ','now') WHERE id = ? AND owner_id = ?",
          [remaining.toString(), s['bag_id'], ownerId],
        );
      } else {
        db.execute('DELETE FROM bags WHERE id = ? AND owner_id = ?', [s['bag_id'], ownerId]);
      }
      db.execute("UPDATE sync_conflicts SET seen = 1, resolution = 'sale-re-recorded' WHERE owner_id = ? AND id = ?", [ownerId, conflictId]);
      db.execute('COMMIT');
    } catch (_) {
      db.execute('ROLLBACK');
      rethrow;
    }
    return SaleRecovery(SaleRecoveryStatus.recorded, bagWeight: remaining, soldGrams: check.soldGrams);
  }

  /// المستخدم يقرر صراحةً أن البيع المتراجَع عنه مكرر وليس عملية فعلية ثانية. تُحفظ بياناته كما هي.
  static bool declareSaleDuplicate(Database db, String ownerId, int conflictId) {
    final n = db.select(
      "SELECT 1 FROM sync_conflicts WHERE owner_id = ? AND id = ? AND kind = 'sale-rolled-back' AND (resolution IS NULL)",
      [ownerId, conflictId],
    );
    if (n.isEmpty) return false;
    db.execute("UPDATE sync_conflicts SET seen = 1, resolution = 'sale-declared-duplicate' WHERE owner_id = ? AND id = ?", [ownerId, conflictId]);
    return true;
  }

  SyncEngine._forRestore(this._db, this.ownerId)
      : _remote = _NoRemote(),
        _chunkSize = kMaxChangesPerPush;

  // ---- تحويل الصفوف ----

  Map<String, Object?> _toRemote(_Table t, Map<String, Object?> r) {
    final m = <String, Object?>{'id': r['id']};
    t.cols.forEach((c, k) {
      final v = r[c];
      m[c] = v == null
          ? null
          : switch (k) {
              _K.text => v,
              _K.dec => normalizeDecimalText(v as String),
              _K.ts => normalizeTimestamp(v as String),
              _K.intv => v,
              _K.boolean => (v as int) == 1,
              _K.json => jsonDecode(v as String),
            };
    });
    return m;
  }

  Map<String, Object?> _fromRemote(_Table t, Map<String, Object?> r) {
    final m = <String, Object?>{};
    t.cols.forEach((c, k) {
      final v = r[c];
      m[c] = v == null
          ? null
          : switch (k) {
              _K.text => v.toString(),
              _K.dec => normalizeDecimalText(v.toString()),
              _K.ts => normalizeTimestamp(v.toString()),
              _K.intv => v is int ? v : int.parse(v.toString()),
              _K.boolean => (v == true || v == 1) ? 1 : 0,
              _K.json => v is String ? v : jsonEncode(v),
            };
    });
    return m;
  }

  /// صيغة المحتوى القانونية: بلا أزمنة الإنشاء والتعديل (الخادم يضعها) وبمفاتيح مرتبة.
  String _canon(Map<String, Object?> remoteForm) {
    final m = <String, Object?>{};
    for (final k in remoteForm.keys) {
      if (k == 'updated_at' || k == 'created_at' || k == 'owner_id' || k == 'rev') continue;
      // هدف قديم بلا أصل: يُحذف المفتاح الفارغ حتى لا يتغير محتوى الأهداف القائمة (ولا تظهر تعارضات كاذبة بعد الترقية).
      if (k == 'asset_code' && remoteForm[k] == null && remoteForm.containsKey('metal')) continue;
      m[k] = remoteForm[k];
    }
    return jsonEncode(_sortJson(m));
  }

  String _canonLocal(_Table t, Row l) => _canon(_toRemote(t, l));

  String _canonRemote(_Table t, String id, RemoteRow r) =>
      _canon(_toRemote(t, {..._fromRemote(t, r.data), 'id': id}));

  // ---- حالة المزامنة المحلية ----

  Map<String, Row> _localRows(_Table t) => {
        for (final r in _db.select('SELECT * FROM ${t.name} WHERE owner_id = ?', [ownerId])) r['id'] as String: r,
      };

  Map<String, Row> _stateRows(_Table t) => {
        for (final r in _db.select('SELECT * FROM sync_state WHERE owner_id = ? AND tbl = ?', [ownerId, t.name]))
          r['row_id'] as String: r,
      };

  Set<String> _localTombs(_Table t) => {
        for (final r in _db.select('SELECT row_id FROM sync_tombstones WHERE owner_id = ? AND tbl = ?', [ownerId, t.name]))
          r['row_id'] as String,
      };

  void _link(_Table t, String id, String content, int rev) => _db.execute(
        'INSERT OR REPLACE INTO sync_state (owner_id, tbl, row_id, content, remote_rev) VALUES (?, ?, ?, ?, ?)',
        [ownerId, t.name, id, content, rev],
      );

  void _clearState(_Table t, String id) {
    _db.execute('DELETE FROM sync_state WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
    _db.execute('DELETE FROM sync_tombstones WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
  }

  void _saveConflict(_Table t, String id, String kind, Row? local, RemoteRow? remote) => _db.execute(
        'INSERT INTO sync_conflicts (owner_id, tbl, row_id, kind, local_json, remote_json, at) VALUES (?, ?, ?, ?, ?, ?, ?)',
        [
          ownerId,
          t.name,
          id,
          kind,
          local == null ? null : jsonEncode(_sortJson(_toRemote(t, local))),
          remote == null ? null : jsonEncode(_sortJson(remote.data)),
          DateTime.now().toUtc().toIso8601String(),
        ],
      );

  /// يكتب صفًّا بعيدًا محليًّا (UPSERT لا REPLACE حتى لا يُحذف أبناؤه بالتسلسل).
  /// يعيد false إن كان المعرف يخص مالكًا محليًّا آخر.
  bool _writeLocal(_Table t, String id, Map<String, Object?> vals) {
    final other = _db.select('SELECT owner_id FROM ${t.name} WHERE id = ?', [id]);
    if (other.isNotEmpty && other.first['owner_id'] != ownerId) return false;
    final cols = ['id', 'owner_id', ...vals.keys];
    final args = [id, ownerId, ...vals.values];
    final sets = vals.keys.map((c) => '$c = excluded.$c').join(', ');
    _db.execute(
      'INSERT INTO ${t.name} (${cols.join(',')}) VALUES (${List.filled(cols.length, '?').join(',')}) '
      'ON CONFLICT(id) DO UPDATE SET $sets',
      args,
    );
    return true;
  }

  void _deleteLocal(_Table t, String id) {
    // نحذف حالة المزامنة أولًا حتى لا يعدّه المشغّل حذفًا محليًّا يُدفع للخادم.
    _clearState(t, id);
    _db.execute('DELETE FROM ${t.name} WHERE owner_id = ? AND id = ?', [ownerId, id]);
  }

  bool _applyRemote(_Table t, String id, RemoteRow r, SyncReport rep) {
    if (!_writeLocal(t, id, _fromRemote(t, r.data))) {
      rep.failures.add(tr('${t.name}/$id: المعرف مستخدم عند مالك محلي آخر؛ لم يُسحب', '${t.name}/$id: the id belongs to another local owner; not pulled'));
      return false;
    }
    _link(t, id, _canonRemote(t, id, r), r.rev);
    return true;
  }

  // ---- التشغيل ----

  Future<SyncReport> sync() async {
    final rep = SyncReport();
    for (var attempt = 0; attempt < 3; attempt++) {
      final RemoteSnapshot snap;
      try {
        snap = await _remote.pull();
      } catch (e) {
        rep.diagnostics.add('pull: ${e.runtimeType}');
        rep.failures.add(tr('تعذر الجلب: لم يتغير شيء محليًّا', 'Could not fetch from the server. Nothing changed on this device.'));
        return rep;
      }
      if (!snap.complete) {
        rep.failures.add(tr('لقطة الخادم ناقصة: لم يتغير شيء (الغياب ليس حذفًا)', 'The server snapshot was incomplete. Nothing changed (missing is not deleted).'));
        return rep;
      }
      final rc = _Reconciler(this, snap, rep);
      try {
        _db.execute('BEGIN IMMEDIATE');
        try {
          for (final t in _tables) {
            _reconcileTable(t, rc);
          }
          _db.execute('COMMIT');
        } catch (_) {
          _db.execute('ROLLBACK');
          rethrow;
        }
      } catch (e) {
        rep.diagnostics.add('local-apply: ${e.runtimeType}');
        rep.failures.add(tr('تعذرت المطابقة المحلية. لم يتغير شيء على الجهاز.', 'Could not apply the changes locally. Nothing changed on this device.'));
        return rep;
      }
      if (rc.planned.isEmpty) return rep;

      // إدراج/تعديل بترتيب الجداول، ثم الحذف بالعكس (الأبناء قبل الآباء).
      final order = {for (var i = 0; i < _tables.length; i++) _tables[i].name: i};
      final writes = rc.planned.where((p) => p.op.kind != PushOpKind.delete).toList()
        ..sort((a, b) => order[a.op.table]!.compareTo(order[b.op.table]!));
      final dels = rc.planned.where((p) => p.op.kind == PushOpKind.delete).toList()
        ..sort((a, b) => order[b.op.table]!.compareTo(order[a.op.table]!));
      final batch = [...writes, ...dels];

      // دفع مجزّأ: كل جزء ذرّي في الخادم، والأجزاء المثبتة تُسجَّل محليًّا فورًا. لو تعارض جزء أو انقطع،
      // الأجزاء السابقة ثابتة (المطابقة التالية تتعامل معها كمزامنة سابقة) والباقي يُعاد تخطيطه بعد جلب جديد.
      final plan = planPushChunks(batch, max: _chunkSize);
      for (final q in plan.quarantined) {
        if (!rep.quarantined.contains(q)) rep.quarantined.add(q);
      }
      final chunks = plan.chunks;
      var conflicted = false;
      for (final chunk in chunks) {
        final r = await _pushChunk(chunk, rep);
        if (r == _ChunkResult.fatal) return rep;
        if (r == _ChunkResult.conflict) {
          conflicted = true;
          break;
        }
      }
      if (!conflicted) return rep;
      // تعارض: الخادم لم يطبق شيئًا؛ نجلب من جديد ونحسم ونعيد.
    }
    rep.failures.add(tr('تعارض متكرر مع الخادم؛ ستُعاد المحاولة في المزامنة التالية', 'Repeated conflict with the server; it will be retried on the next sync.'));
    return rep;
  }

  /// يدفع جزءًا. لو رفض الخادم الحجم (sync_cap_* أو قيد حجم تقرير الزكاة) لا نُسقط الباقي: نقسم الجزء إلى
  /// وحداته الذرّية ونُعيد دفع كل وحدة وحدها؛ ما رُفض منفردًا يُعزل (دائم، لا يُعاد بالمحاولة) ويكمل الباقي.
  /// الرسائل للمستخدم لا تحوي نص استثناء الخادم الخام.
  Future<_ChunkResult> _pushChunk(List<_Planned> chunk, SyncReport rep, {bool split = true}) async {
    final PushResult res;
    try {
      res = await _remote.push([for (final p in chunk) p.op]);
    } catch (e) {
      final msg = '$e';
      final alertsCap = msg.contains('alerts_cap') || msg.contains('alert limit') || msg.contains('too many alerts');
      // اقتران بأسماء الخادم: رسائل 'sync_cap_*' في sync_push (0021) واسم قيد zakat_report_json_size (0021).
      // تغيير أيٍّ منها في الخادم يكسر هذا التصنيف؛ يغطيه test/sync_chunking_test.dart ومعاينة tool/f14_live.py.
      final syncCap = msg.contains('sync_cap_') || msg.contains('zakat_report_json_size');
      if (alertsCap) {
        rep.failures.add(tr('المزامنة اتوقفت لأن عدد التنبيهات عدّى الحد الأقصى (٢٠٠). امسح تنبيهات زيادة ثم حاول تاني.', 'Sync stopped because the number of alerts passed the limit (200). Delete some alerts and try again.'));
        return _ChunkResult.fatal;
      }
      if (syncCap) {
        final units = _unitsOf(chunk);
        if (units.length > 1 && split) {
          for (final u in units) {
            final r = await _pushChunk(u, rep, split: false);
            if (r != _ChunkResult.ok) return r;
          }
          return _ChunkResult.ok;
        }
        // وحدة واحدة رفضها الخادم لحجمها: عزل دائم لا يُعاد بالمحاولة، ولا يمس الوحدات الصالحة.
        final first = chunk.first;
        final key = _unitKey(first) ?? '${first.op.table}:${first.op.id}';
        final l = _unitLabel(key);
        if (!rep.quarantined.contains(l)) rep.quarantined.add(l);
        return _ChunkResult.ok;
      }
      rep.diagnostics.add('push: ${e.runtimeType}');
      rep.failures.add(tr('الرفع لم يكتمل (لم يُثبَّت هذا الجزء في الخادم أو لم نعرف). بياناتك المحلية سليمة وهنعيد المحاولة.', 'The upload did not finish (we cannot tell whether this part was saved on the server). Your local data is safe and it will be retried.'));
      return _ChunkResult.fatal;
    }
    if (!res.ok) return _ChunkResult.conflict;
    _commitPush(chunk, res, rep);
    return _ChunkResult.ok;
  }

  void _commitPush(List<_Planned> batch, PushResult res, SyncReport rep) {
    _db.execute('BEGIN IMMEDIATE');
    try {
      for (final p in batch) {
        final t = _tables.firstWhere((x) => x.name == p.op.table);
        final id = p.op.id;
        if (p.op.kind == PushOpKind.delete) {
          final still = _db.select('SELECT 1 FROM ${t.name} WHERE owner_id = ? AND id = ?', [ownerId, id]).isNotEmpty;
          if (!still) _clearState(t, id);
          rep.deletedRemote++;
        } else {
          final rev = res.revs['${t.name}/$id'];
          if (rev == null) {
            rep.failures.add(tr('${t.name}/$id: الخادم لم يُرجع رقم نسخة', '${t.name}/$id: the server did not return a version number'));
            continue;
          }
          _link(t, id, p.content!, rev);
          rep.pushed++;
        }
      }
      _db.execute('COMMIT');
    } catch (e) {
      _db.execute('ROLLBACK');
      rep.diagnostics.add('commit-result: ${e.runtimeType}');
      rep.failures.add(tr('تعذر تسجيل نتيجة الرفع. بياناتك المحلية سليمة وهنعيد المحاولة.', 'Could not record the upload result. Your local data is safe and it will be retried.'));
    }
  }

  void _reconcileTable(_Table t, _Reconciler rc) {
    final rep = rc.rep;
    final local = _localRows(t);
    final state = _stateRows(t);
    final ltombs = _localTombs(t);
    final remote = rc.snap.rows[t.name] ?? const <String, RemoteRow>{};
    final rtombs = rc.snap.tombstones[t.name] ?? const <String, int>{};
    final ids = {...local.keys, ...state.keys, ...ltombs, ...remote.keys};

    Map<String, Object?> pushRow(Row l) => _toRemote(t, l)..remove('updated_at');

    for (final id in ids) {
      final l = local[id];
      final s = state[id];
      final r = remote[id];
      final hasRemoteTomb = rtombs.containsKey(id);
      final lt = ltombs.contains(id);

      if (t.name == 'sales' && l != null && s == null && r == null && rc.lostBags.contains(l['bag_id'])) {
        // بيع محلي لم يُرفع على كيس حسم الخادم تعديله: نتراجع عن البيع ونحفظه، لئلا يُحسب مرتين.
        _saveConflict(t, id, 'sale-rolled-back', l, null);
        _db.execute('DELETE FROM sales WHERE owner_id = ? AND id = ?', [ownerId, id]);
        rep.conflicts++;
        continue;
      }
      if (l != null) {
        final lc = _canonLocal(t, l);
        if (s == null) {
          // لم يُزامَن هذا الصف من قبل (أول مزامنة، أو رفع انقطع).
          if (r == null) {
            rc.planned.add(_Planned(PushOp(t.name, PushOpKind.insert, id, row: pushRow(l)), lc));
          } else {
            final rcn = _canonRemote(t, id, r);
            final saleAmbiguous =
                t.name == 'bags' && rc.pendingSaleBags(_tables.firstWhere((x) => x.name == 'sales')).contains(id);
            if (rcn == lc && !saleAmbiguous) {
              _link(t, id, lc, r.rev); // نفس المحتوى: رفع سابق ثبت وضاع ردّه، أو جهاز آخر زامنه
            } else if (!t.mutable) {
              _saveConflict(t, id, 'snapshot-differs', l, r);
              _link(t, id, lc, r.rev);
              rep.conflicts++;
            } else {
              _saveConflict(t, id, 'first-sync-differs', l, r);
              rc.lostBags.add(id);
              if (_applyRemote(t, id, r, rep)) rep.conflicts++;
            }
          }
        } else {
          final dirty = t.mutable && lc != s['content'];
          if (r != null) {
            if (r.rev == s['remote_rev']) {
              if (dirty) {
                rc.planned.add(_Planned(
                    PushOp(t.name, PushOpKind.update, id, baseRev: r.rev, row: pushRow(l)), lc));
              }
            } else {
              final rcn = _canonRemote(t, id, r);
              // تطابق المحتوى يعني «رفعنا نحن وضاع الرد» فقط إن لم يبقَ بيع محلي معلّق على هذا الكيس؛
              // وإلا قد يكون جهاز آخر باع بالقدر نفسه فتتطابق الأوزان صدفة ويُعدّ البيعان على كيس نقص مرة واحدة.
              final sameButSaleAmbiguous =
                  t.name == 'bags' && dirty && rc.pendingSaleBags(_tables.firstWhere((x) => x.name == 'sales')).contains(id);
              if (rcn == lc && !sameButSaleAmbiguous) {
                _link(t, id, lc, r.rev);
              } else if (!t.mutable) {
                _saveConflict(t, id, 'snapshot-differs', l, r);
                _link(t, id, lc, r.rev);
                rep.conflicts++;
              } else if (!dirty) {
                if (_applyRemote(t, id, r, rep)) rep.pulledUpdated++;
              } else {
                _saveConflict(t, id, 'both-edited', l, r);
                rc.lostBags.add(id);
                if (_applyRemote(t, id, r, rep)) rep.conflicts++;
              }
            }
          } else if (hasRemoteTomb) {
            // حذف صريح مسجَّل في الخادم.
            if (dirty) {
              _saveConflict(t, id, 'edited-here-deleted-there', l, null);
              rc.lostBags.add(id);
              rep.conflicts++;
            }
            _deleteLocal(t, id);
            rep.deletedLocal++;
          } else {
            // غياب بلا شاهد حذف: ليس حذفًا (جلب ناقص أو رفع جزئي سابق). نعيد رفع المحلي.
            rc.planned.add(_Planned(PushOp(t.name, PushOpKind.insert, id, row: pushRow(l)), lc));
          }
        }
      } else if (lt) {
        if (r != null) {
          if (s != null && r.rev == s['remote_rev']) {
            rc.planned.add(_Planned(PushOp(t.name, PushOpKind.delete, id, baseRev: r.rev), null));
          } else {
            _saveConflict(t, id, 'deleted-here-edited-there', null, r);
            rc.lostBags.add(id);
            _db.execute('DELETE FROM sync_tombstones WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
            if (_applyRemote(t, id, r, rep)) rep.conflicts++;
          }
        } else {
          _clearState(t, id); // الخادم لا يملكه أصلًا
        }
      } else if (r != null) {
        if (_applyRemote(t, id, r, rep)) rep.pulledNew++;
      } else if (s != null) {
        _clearState(t, id);
      }
    }
  }
}

class _NoRemote implements RemoteStore {
  @override
  Future<RemoteSnapshot> pull() => throw UnsupportedError('restore only');
  @override
  Future<PushResult> push(List<PushOp> ops) => throw UnsupportedError('restore only');
}

/// تعارض محفوظ: ما خسره المستخدم محليًّا أمام الخادم (أو بيع تم التراجع عنه).
enum SaleRecoveryStatus { ok, recorded, possibleDuplicate, alreadyRecorded, bagMissing, insufficientBalance, notRecoverable }

class SaleRecovery {
  const SaleRecovery(this.status, {this.bagWeight, this.soldGrams});
  final SaleRecoveryStatus status;
  final Decimal? bagWeight;
  final Decimal? soldGrams;
}

class SavedConflict {
  const SavedConflict({
    required this.id,
    required this.table,
    required this.rowId,
    required this.kind,
    required this.local,
    required this.remote,
    required this.at,
    required this.seen,
    required this.resolution,
  });
  final int id;
  final String table;
  final String rowId;
  final String kind;
  final Map<String, Object?>? local;
  final Map<String, Object?>? remote;
  final DateTime at;
  final bool seen;
  final String? resolution;

  /// بيع تم التراجع عنه ولم يُحسم محاسبيًّا (لا إعادة تسجيل ولا إقرار تكرار): «تمت المراجعة» وحدها لا تحسمه.
  bool get isUnresolvedSale => kind == 'sale-rolled-back' && resolution != 'sale-re-recorded' && resolution != 'sale-declared-duplicate';

  bool get canRestore =>
      local != null && kind != 'sale-rolled-back' && kind != 'snapshot-differs' && table != 'sales' && table != 'zakat_records' && resolution != 'restored-local';
}
