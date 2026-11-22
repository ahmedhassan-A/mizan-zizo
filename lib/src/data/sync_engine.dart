import 'dart:convert';

import 'package:decimal/decimal.dart';
import 'package:sqlite3/sqlite3.dart';

/// واجهة المخزن البعيد (سوبا بيز لاحقًا). كل عملية تخص المالك الحالي فقط؛
/// عزل الصفوف بين الحسابات تفرضه سياسات RLS في الخادم، لا هذا الكود.
/// الصفوف بأسماء أعمدة الخادم: الأعداد العشرية نصوص، الأزمنة ISO، المنطقي bool،
/// وتقرير الزكاة كائن JSON.
abstract class RemoteStore {
  Future<List<Map<String, Object?>>> list(String table);

  /// إدراج أو تحديث صف قابل للتعديل؛ يعيد الصف كما خُزّن (يحمل updated_at الخادم).
  Future<Map<String, Object?>> upsert(String table, Map<String, Object?> row);

  /// إدراج صف للقراءة فقط (مبيعات، سجل زكاة)؛ لا يعدّل صفًّا موجودًا.
  Future<void> insertOnly(String table, Map<String, Object?> row);

  Future<void> delete(String table, String id);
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

class SyncReport {
  int pushed = 0;
  int pulledNew = 0;
  int pulledUpdated = 0;
  int deletedRemote = 0;
  int deletedLocal = 0;

  /// تعارضات تعديل مزدوج حُسمت بالأحدث (محلي أو بعيد).
  int conflicts = 0;
  final List<String> failures = [];
  bool get ok => failures.isEmpty;
}

/// مزامنة المحلي أولًا مع الخادم لمالك مسجَّل واحد.
///
/// - الجلب كاملًا قبل أي كتابة محلية: فشل الشبكة في الجلب لا يغيّر شيئًا.
/// - الصفوف القابلة للتعديل: `sync_row` يحفظ نسخة الصف المحلية والبعيدة عند آخر مزامنة؛
///   تغيّر المحلي فقط يُدفع، تغيّر البعيد فقط يُسحب، وتغيّر الاثنين يُحسم بالأحدث
///   (مقارنة ساعة الجهاز بساعة الخادم: هذا تقدير يتأثر بانحراف الساعات).
/// - الحذف المحلي يُسجَّل بمشغّل SQLite في `sync_tombstones` ويُدفع حتى ينجح (يتحمل الانقطاع).
///   تعديل بعيد أحدث من الحذف يمنع الحذف ويُسحب.
/// - الحذف البعيد (صف كنا قد زامناه ثم غاب) يُحذف محليًّا إلا إن عُدّل محليًّا، فيبقى ويُرفع.
/// - المبيعات وسجلات الزكاة لقطات: تُدرج مرة، لا تُعدَّل أبدًا في أي اتجاه.
/// - «local» (الضيف) مرفوض: لا يُرسل شيء قبل تسجيل الدخول.
class SyncEngine {
  SyncEngine({required Database db, required this.ownerId, required RemoteStore remote})
      : _db = db,
        // ignore: prefer_initializing_formals
        _remote = remote {
    if (!ownerId.startsWith('u:')) {
      throw ArgumentError('المزامنة لحساب مسجَّل فقط، لا للضيف');
    }
    ensureSchema(db);
  }

  final Database _db;
  final String ownerId;
  final RemoteStore _remote;

  /// يُنشئ جداول المزامنة والمشغّلات إن لم تكن موجودة (آمن للتكرار، لا يمس الجداول الأصلية).
  static void ensureSchema(Database db) {
    db.execute('''
      CREATE TABLE IF NOT EXISTS sync_row (
        owner_id TEXT NOT NULL,
        tbl TEXT NOT NULL,
        row_id TEXT NOT NULL,
        local_ver TEXT NOT NULL DEFAULT '',
        remote_ver TEXT NOT NULL DEFAULT '',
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
    for (final t in _tables) {
      final exists = db.select("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?", [t.name]).isNotEmpty;
      if (!exists) continue;
      db.execute('''
        CREATE TRIGGER IF NOT EXISTS sync_del_${t.name} AFTER DELETE ON ${t.name}
        WHEN old.owner_id LIKE 'u:%' AND EXISTS (SELECT 1 FROM sync_row WHERE owner_id = old.owner_id AND tbl = '${t.name}' AND row_id = old.id)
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

  // ---- تحويل الصفوف ----

  Map<String, Object?> _toRemote(_Table t, Row r) {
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

  /// قيم محلية (بصيغة SQLite) من صف بعيد.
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

  String _ver(_Table t, Row r) => t.mutable ? normalizeTimestamp(r['updated_at'] as String) : '';

  String _remoteVer(_Table t, Map<String, Object?> r) => t.mutable ? normalizeTimestamp('${r['updated_at']}') : '';

  // ---- حالة المزامنة ----

  Map<String, Row> _localRows(_Table t) => {
        for (final r in _db.select('SELECT * FROM ${t.name} WHERE owner_id = ?', [ownerId])) r['id'] as String: r,
      };

  Map<String, Row> _syncRows(_Table t) => {
        for (final r in _db.select('SELECT * FROM sync_row WHERE owner_id = ? AND tbl = ?', [ownerId, t.name]))
          r['row_id'] as String: r,
      };

  Map<String, String> _tombstones(_Table t) => {
        for (final r in _db.select('SELECT * FROM sync_tombstones WHERE owner_id = ? AND tbl = ?', [ownerId, t.name]))
          r['row_id'] as String: r['deleted_at'] as String,
      };

  void _setSync(_Table t, String id, String localVer, String remoteVer) => _db.execute(
        'INSERT OR REPLACE INTO sync_row (owner_id, tbl, row_id, local_ver, remote_ver) VALUES (?, ?, ?, ?, ?)',
        [ownerId, t.name, id, localVer, remoteVer],
      );

  /// يكتب صفًّا بعيدًا محليًّا بلا تمرير على مسارات التطبيق (لا يرفع updated_at).
  /// يعيد false إن كان المعرف يخص مالكًا محليًّا آخر (لا نكتب فوقه).
  bool _writeLocal(_Table t, String id, Map<String, Object?> vals) {
    final other = _db.select('SELECT owner_id FROM ${t.name} WHERE id = ?', [id]);
    if (other.isNotEmpty && other.first['owner_id'] != ownerId) return false;
    final cols = ['id', 'owner_id', ...vals.keys];
    final args = [id, ownerId, ...vals.values];
    // UPSERT لا REPLACE: REPLACE يحذف الصف فيُفعّل حذف الأبناء المتسلسل (أحداث التنبيهات).
    final sets = vals.keys.map((c) => '$c = excluded.$c').join(', ');
    _db.execute(
      'INSERT INTO ${t.name} (${cols.join(',')}) VALUES (${List.filled(cols.length, '?').join(',')}) '
      'ON CONFLICT(id) DO UPDATE SET $sets',
      args,
    );
    return true;
  }

  void _deleteLocal(_Table t, String id) {
    // نحذف سجل المزامنة أولًا حتى لا يعدّه المشغّل حذفًا محليًّا يُدفع للخادم.
    _db.execute('DELETE FROM sync_row WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
    _db.execute('DELETE FROM ${t.name} WHERE owner_id = ? AND id = ?', [ownerId, id]);
    _db.execute('DELETE FROM sync_tombstones WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
  }

  // ---- التشغيل ----

  Future<SyncReport> sync() async {
    final report = SyncReport();
    final remoteRows = <String, Map<String, Map<String, Object?>>>{};
    try {
      for (final t in _tables) {
        remoteRows[t.name] = {
          for (final r in await _remote.list(t.name)) r['id'] as String: r,
        };
      }
    } catch (e) {
      report.failures.add('تعذر الجلب: لم يتغير شيء محليًّا ($e)');
      return report;
    }
    for (final t in _tables) {
      try {
        await _syncTable(t, remoteRows[t.name]!, report);
      } catch (e) {
        report.failures.add('${t.name}: $e');
      }
    }
    return report;
  }

  Future<void> _syncTable(_Table t, Map<String, Map<String, Object?>> remote, SyncReport rep) async {
    final local = _localRows(t);
    final sync = _syncRows(t);
    final tombs = _tombstones(t);

    final toPush = <String>[];
    final toRemoteDelete = <String>[];

    _db.execute('BEGIN IMMEDIATE');
    try {
      // 1) حذف محلي معلّق.
      for (final e in tombs.entries) {
        final id = e.key;
        final r = remote[id];
        final s = sync[id];
        if (r == null) {
          _db.execute('DELETE FROM sync_tombstones WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
          _db.execute('DELETE FROM sync_row WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
          continue;
        }
        final remoteEdited = t.mutable && s != null && _remoteVer(t, r) != s['remote_ver'];
        final newerThanDelete = t.mutable &&
            DateTime.parse(_remoteVer(t, r)).isAfter(DateTime.parse(normalizeTimestamp(e.value)));
        if (remoteEdited && newerThanDelete) {
          // تعديل بعيد أحدث من الحذف: لا نحذفه، يُسحب أدناه.
          _db.execute('DELETE FROM sync_tombstones WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
          _db.execute('DELETE FROM sync_row WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
          sync.remove(id);
          rep.conflicts++;
        } else {
          toRemoteDelete.add(id);
        }
      }

      // 2) صفوف بعيدة.
      for (final e in remote.entries) {
        final id = e.key;
        if (toRemoteDelete.contains(id)) continue;
        final r = e.value;
        final l = local[id];
        final s = sync[id];
        if (l == null) {
          if (_writeLocal(t, id, _fromRemote(t, r))) {
            _setSync(t, id, t.mutable ? normalizeTimestamp('${r['updated_at']}') : '', _remoteVer(t, r));
            rep.pulledNew++;
          } else {
            rep.failures.add('${t.name}/$id: المعرف مستخدم عند مالك محلي آخر؛ لم يُسحب');
          }
          continue;
        }
        if (!t.mutable) {
          if (s == null) _setSync(t, id, '', '');
          continue; // لقطة: لا تعديل في أي اتجاه
        }
        final localVer = _ver(t, l);
        final remoteVer = _remoteVer(t, r);
        if (s == null) {
          // نفس المعرف أُنشئ محليًّا وبعيدًا بلا مزامنة سابقة: الأحدث يفوز.
          if (localVer == remoteVer) {
            _setSync(t, id, localVer, remoteVer);
          } else if (DateTime.parse(localVer).isAfter(DateTime.parse(remoteVer))) {
            toPush.add(id);
            rep.conflicts++;
          } else {
            _applyRemote(t, id, r, rep, conflict: true);
          }
          continue;
        }
        final localDirty = localVer != s['local_ver'];
        final remoteChanged = remoteVer != s['remote_ver'];
        if (localDirty && remoteChanged) {
          rep.conflicts++;
          if (DateTime.parse(localVer).isAfter(DateTime.parse(remoteVer))) {
            toPush.add(id);
          } else {
            _applyRemote(t, id, r, rep);
          }
        } else if (localDirty) {
          toPush.add(id);
        } else if (remoteChanged) {
          _applyRemote(t, id, r, rep);
        }
      }

      // 3) صفوف محلية غير موجودة بعيدًا.
      for (final e in local.entries) {
        final id = e.key;
        if (remote.containsKey(id)) continue;
        final s = sync[id];
        if (s == null) {
          toPush.add(id); // جديد
        } else if (t.mutable && _ver(t, e.value) != s['local_ver']) {
          toPush.add(id); // حُذف بعيدًا لكن عُدّل محليًّا: نحفظ التعديل
          rep.conflicts++;
        } else if (!tombs.containsKey(id)) {
          _deleteLocal(t, id);
          rep.deletedLocal++;
        }
      }
      _db.execute('COMMIT');
    } catch (_) {
      _db.execute('ROLLBACK');
      rethrow;
    }

    // الدفع بعد إغلاق المعاملة المحلية: كل عملية مستقلة وقابلة لإعادة المحاولة.
    for (final id in toRemoteDelete) {
      try {
        await _remote.delete(t.name, id);
        _db.execute('DELETE FROM sync_tombstones WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
        _db.execute('DELETE FROM sync_row WHERE owner_id = ? AND tbl = ? AND row_id = ?', [ownerId, t.name, id]);
        rep.deletedRemote++;
      } catch (e) {
        rep.failures.add('${t.name}/$id حذف: $e');
      }
    }
    for (final id in toPush) {
      final row = _db.select('SELECT * FROM ${t.name} WHERE owner_id = ? AND id = ?', [ownerId, id]);
      if (row.isEmpty) continue; // حُذف أثناء ذلك: يتكفل به الحذف المعلّق
      final l = row.first;
      try {
        if (t.mutable) {
          final stored = await _remote.upsert(t.name, _toRemote(t, l));
          _setSync(t, id, _ver(t, l), _remoteVer(t, stored));
        } else {
          await _remote.insertOnly(t.name, _toRemote(t, l));
          _setSync(t, id, '', '');
        }
        rep.pushed++;
      } catch (e) {
        rep.failures.add('${t.name}/$id دفع: $e');
      }
    }
  }

  void _applyRemote(_Table t, String id, Map<String, Object?> r, SyncReport rep, {bool conflict = false}) {
    final vals = _fromRemote(t, r);
    if (_writeLocal(t, id, vals)) {
      _setSync(t, id, normalizeTimestamp('${r['updated_at']}'), _remoteVer(t, r));
      rep.pulledUpdated++;
    }
  }
}
