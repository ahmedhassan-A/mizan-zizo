import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:decimal/decimal.dart';

import '../core/assets/catalog.dart';
import '../engines/alert_engine.dart';
import 'alerts_db.dart';
import 'portfolio_db.dart';
import 'zakat_record.dart';
import '../features/zakat/zakat_pdf.dart' show ZakatReportData;
import 'package:sqlite3/sqlite3.dart' show Database;

/// النسخة الاحتياطية المحمولة (12.6أ، القناة 1): ملف JSON بيانات المستخدم المحلية فقط.
///
/// بصمة التحقق تكشف التلف العرضي فقط: من يحرر الملف يستطيع إعادة حسابها، فهي ليست توثيقًا ولا حماية من التلاعب.
///
/// حدود صادقة:
/// - الملف **غير مشفر** في هذا البناء: التشفير بكلمة سر «قرار تصميم مقترح» لم يعتمده المالك بعد.
/// - بصمة التحقق (SHA-256) تكشف الملف الناقص أو المشوه عرضيًّا، ولا توثّق المصدر ولا تمنع التلاعب.
/// - لا أسرار: القائمة البيضاء حقول المحفظة والأهداف والمبيعات وقواعد التنبيه فقط.
const kBackupFormat = 'mizan-backup';
/// 1: محفظة وأهداف ومبيعات وتنبيهات. 2: يضيف سجلات الزكاة المحفوظة. ملفات v1 تُقرأ كما هي
/// ولا تمسّ السجلات المحلية عند الاستبدال (غياب الحقل ≠ «لا سجلات»).
const kBackupFormatVersion = 3;

class BackupFormatException implements Exception {
  const BackupFormatException(this.message, {this.en});
  final String message;

  /// نسخة إنجليزية للعرض لو وُجدت.
  final String? en;
  @override
  String toString() => message;
}

class BackupSnapshot {
  const BackupSnapshot({
    this.bags = const [],
    this.goals = const [],
    this.sales = const [],
    this.alerts = const [],
    this.zakatRecords = const [],
    this.hasZakatRecords = true,
  });

  final List<Bag> bags;
  final List<Goal> goals;
  final List<Sale> sales;
  final List<AlertRule> alerts;
  final List<ZakatRecord> zakatRecords;

  /// false لملف v1 الذي لا يعرف السجلات: الاستبدال لا يحذف سجلات محلية بسببه.
  final bool hasZakatRecords;

  int get total => bags.length + goals.length + sales.length + alerts.length + zakatRecords.length;
}

class BackupFile {
  const BackupFile({required this.createdAt, required this.snapshot});
  final DateTime createdAt;
  final BackupSnapshot snapshot;
}

enum RestoreMode { merge, replace }

class RestorePreview {
  const RestorePreview({
    required this.added,
    required this.same,
    required this.conflicts,
    required this.removedOnReplace,
  });

  /// عناصر ستضاف (معرفها غير موجود محليًّا) لكل نوع.
  final Map<String, int> added;

  /// عناصر مطابقة تمامًا لما هو موجود.
  final Map<String, int> same;

  /// معرف موجود محليًّا بمحتوى مختلف: الدمج يُبقي المحلي، والاستبدال يأخذ الملف.
  final Map<String, int> conflicts;

  /// ما سيُحذف محليًّا لو اختير الاستبدال (غير موجود في الملف).
  final Map<String, int> removedOnReplace;
}

String _d(Decimal v) => v.toString();

Map<String, Object?> _bagJson(Bag b) => {
      'id': b.id,
      'assetCode': b.assetCode,
      'weightGrams': _d(b.weightGrams),
      'paidEgpPerGram': _d(b.paidEgpPerGram),
      'makingPaidEgp': _d(b.makingPaidEgp),
      'boughtAt': b.boughtAt.toUtc().toIso8601String(),
      'note': b.note,
    };

Map<String, Object?> _goalJson(Goal g) =>
    {
      'id': g.id,
      'metal': g.metal,
      'targetGrams': _d(g.targetGrams),
      'name': g.name,
      if (g.assetCode != null) 'assetCode': g.assetCode,
    };

Map<String, Object?> _saleJson(Sale s) => {
      'id': s.id,
      'bagId': s.bagId,
      'assetCode': s.assetCode,
      'soldGrams': _d(s.soldGrams),
      'grossEgp': _d(s.grossEgp),
      'feesEgp': _d(s.feesEgp),
      'costBasisEgp': _d(s.costBasisEgp),
      'realizedProfitEgp': _d(s.realizedProfitEgp),
      'soldAt': s.soldAt.toUtc().toIso8601String(),
    };

Map<String, Object?> _alertJson(AlertRule a) => {
      'id': a.id,
      'assetCode': a.assetCode,
      'kind': a.kind.name,
      'direction': a.direction?.name,
      'thresholdEgp': a.thresholdEgp == null ? null : _d(a.thresholdEgp!),
      'changePct': a.changePct == null ? null : _d(a.changePct!),
      'basis': a.basis.name,
      'cooldownMin': a.cooldownMin,
      'active': a.active,
      'lastTriggeredAt': a.lastTriggeredAt?.toUtc().toIso8601String(),
    };

/// ترتيب ثابت بالمعرف: نفس البيانات تعطي نفس الملف والبصمة أيًّا كان ترتيب القراءة.
List<Map<String, Object?>> _sorted<T>(List<T> items, String Function(T) id, Map<String, Object?> Function(T) js) =>
    (items.toList()..sort((x, y) => id(x).compareTo(id(y)))).map(js).toList();

Map<String, Object?> _zakatJson(ZakatRecord r) => {
      'id': r.id,
      'savedAt': r.savedAt.toUtc().toIso8601String(),
      'dueText': r.dueText,
      'reached': r.reached,
      'reportJson': r.reportJson,
    };

Map<String, Object?> _payload(BackupSnapshot s) => {
      'bags': _sorted<Bag>(s.bags, (b) => b.id, _bagJson),
      'goals': _sorted<Goal>(s.goals, (g) => g.id, _goalJson),
      'sales': _sorted<Sale>(s.sales, (x) => x.id, _saleJson),
      'alerts': _sorted<AlertRule>(s.alerts, (x) => x.id, _alertJson),
      'zakatRecords': _sorted<ZakatRecord>(s.zakatRecords, (x) => x.id, _zakatJson),
    };

String _checksum(Object? payload) => sha256.convert(utf8.encode(jsonEncode(payload))).toString();

/// يبني نص ملف النسخة الاحتياطية.
String encodeBackup(BackupSnapshot snapshot, {required DateTime now}) {
  // لا نُنتج ملفًا ترفضه الاستعادة لاحقًا: نفشل الآن بوضوح ولا نستبعد شيئًا بصمت، والبيانات المحلية لا تُمس.
  for (final z in snapshot.zakatRecords) {
    if (!zakatReportWithinCaps(z.reportJson)) {
      throw const BackupFormatException(
          'في سجل زكاة قديم أكبر من الحد المسموح، فالنسخة مااتعملتش عشان ماتبقاش ملف مش هيتفتح. بياناتك سليمة على جهازك. ماتمسحش سجلات الزكاة؛ لسه مفيش حل تلقائي لنسخة فيها السجل ده.',
          en: 'An old zakat record is over the size limit, so the backup was not made (it would not be restorable). Your data is intact on this device. Do not delete zakat records; there is no automatic fix yet for a backup containing this record.');
    }
  }
  final payload = _payload(snapshot);
  return const JsonEncoder.withIndent('  ').convert({
    'format': kBackupFormat,
    'formatVersion': kBackupFormatVersion,
    'createdAt': now.toUtc().toIso8601String(),
    'counts': {
      'bags': snapshot.bags.length,
      'goals': snapshot.goals.length,
      'sales': snapshot.sales.length,
      'alerts': snapshot.alerts.length,
      'zakatRecords': snapshot.zakatRecords.length,
    },
    'checksum': _checksum(payload),
    'payload': payload,
  });
}

T _req<T>(Map<String, dynamic> m, String k, String where) {
  final v = m[k];
  if (v is! T) throw BackupFormatException('الملف تالف: الحقل «$k» ناقص أو غلط في $where');
  return v;
}

Decimal _dec(Map<String, dynamic> m, String k, String where) {
  final v = _req<String>(m, k, where);
  final d = Decimal.tryParse(v);
  if (d == null) throw BackupFormatException('الملف تالف: القيمة «$k» مش رقم في $where');
  return d;
}

DateTime _time(Map<String, dynamic> m, String k, String where) {
  final v = DateTime.tryParse(_req<String>(m, k, where));
  if (v == null) throw BackupFormatException('الملف تالف: التاريخ «$k» غلط في $where');
  return v;
}

List<Map<String, dynamic>> _list(Map<String, dynamic> payload, String k) {
  final v = payload[k];
  if (v is! List) throw BackupFormatException('الملف تالف: القسم «$k» ناقص');
  return [
    for (final e in v)
      if (e is Map<String, dynamic>) e else throw BackupFormatException('الملف تالف: عنصر غلط في «$k»'),
  ];
}

final _idRe = RegExp(r'^[A-Za-z0-9_.:-]{1,64}$');
final Decimal _maxMoney = Decimal.parse('1000000000000');
const int kBackupMaxChars = 12 * 1024 * 1024;
const int kBackupMaxPerList = 50000;
const int kBackupMaxAlerts = 200;

/// حقول البيع المحسوبة (تكلفة/ربح، وأي قيمة ناتجة عن قسمة بدقة 28) تُخزَّن محليًا بدقة المحرك. الخادم numeric(18,6) يقرّبها ولا يرفضها،
/// فالرفض هنا كان سيحبس المستخدم خارج نسخته هو. مدخلات المستخدم المباشرة (وزن، سعر) تبقى بحد 6 خانات مثل الواجهة.
const int _engineScale = 28;

BackupFormatException _bad(String why) => BackupFormatException('الملف مرفوض: $why');

void _idOk(String id, String where, Set<String> seen) {
  if (!_idRe.hasMatch(id)) throw _bad('معرّف غير صالح في $where');
  if (!seen.add(id)) throw _bad('معرّف مكرر في $where');
}

/// حدود مثل قيود الخادم (numeric(18,6) وCHECK): ما يُرفض هنا كان سيعطّل المزامنة كلها لاحقًا (الدفع كله أو لا شيء).
void _money(Decimal d, String what, {bool positive = false, int maxScale = 6}) {
  if (d.scale > maxScale) throw _bad('$what بدقة أكبر من المسموح');
  if (d.abs() >= _maxMoney) throw _bad('$what أكبر من المعقول');
  if (positive ? d <= Decimal.zero : d < Decimal.zero) throw _bad('$what سالب أو صفر');
}

void _signedMoney(Decimal d, String what) {
  if (d.scale > _engineScale || d.abs() >= _maxMoney) throw _bad('$what خارج المعقول');
}

/// يقرأ الملف ويتحقق من هويته وإصداره وبصمته وحقوله. أي خلل يرمي [BackupFormatException]
/// برسالة بالعامية ولا يُعدّل أي بيانات.
BackupFile decodeBackup(String text) {
  if (text.length > kBackupMaxChars) throw _bad('الملف أكبر من المعقول');
  final Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException {
    throw const BackupFormatException('الملف ده مش نسخة احتياطية من ميزان أو ناقص.');
  }
  if (root is! Map<String, dynamic> || root['format'] != kBackupFormat) {
    throw const BackupFormatException('الملف ده مش نسخة احتياطية من ميزان.');
  }
  final version = root['formatVersion'];
  if (version is! int || version < 1) throw const BackupFormatException('إصدار الملف غير معروف.');
  if (version > kBackupFormatVersion) {
    throw const BackupFormatException('الملف ده من إصدار أحدث من التطبيق. حدّث التطبيق الأول.');
  }
  final payload = root['payload'];
  if (payload is! Map<String, dynamic>) throw const BackupFormatException('الملف تالف: مفيش بيانات.');
  if (root['checksum'] != _checksum(payload)) {
    throw const BackupFormatException('الملف تالف أو اتعدّل: بصمة التحقق مش مطابقة.');
  }
  final created = _time(root.cast<String, dynamic>(), 'createdAt', 'الملف');

  void knownAsset(String code, String where) {
    if (!kAssetByCode.containsKey(code)) throw BackupFormatException('كود أصل غير معروف «$code» في $where');
  }

  final bags = <Bag>[
    for (final m in _list(payload, 'bags'))
      () {
        final code = _req<String>(m, 'assetCode', 'قطعة');
        knownAsset(code, 'قطعة');
        return Bag(
          id: _req<String>(m, 'id', 'قطعة'),
          assetCode: code,
          weightGrams: _dec(m, 'weightGrams', 'قطعة'),
          paidEgpPerGram: _dec(m, 'paidEgpPerGram', 'قطعة'),
          makingPaidEgp: _dec(m, 'makingPaidEgp', 'قطعة'),
          boughtAt: _time(m, 'boughtAt', 'قطعة'),
          note: _req<String>(m, 'note', 'قطعة'),
        );
      }(),
  ];
  final goals = <Goal>[
    for (final m in _list(payload, 'goals'))
      Goal(
        id: _req<String>(m, 'id', 'هدف'),
        metal: () {
          final metal = _req<String>(m, 'metal', 'هدف');
          if (metal != 'GOLD' && metal != 'SILVER') throw const BackupFormatException('الملف تالف: معدن الهدف غير معروف');
          return metal;
        }(),
        targetGrams: _dec(m, 'targetGrams', 'هدف'),
        name: _req<String>(m, 'name', 'هدف'),
        assetCode: () {
          final code = m['assetCode'];
          if (code == null) return null;
          if (code is! String) throw const BackupFormatException('الملف تالف: أصل الهدف غير صالح');
          knownAsset(code, 'هدف');
          return code;
        }(),
      ),
  ];
  final sales = <Sale>[
    for (final m in _list(payload, 'sales'))
      () {
        final code = _req<String>(m, 'assetCode', 'عملية بيع');
        knownAsset(code, 'عملية بيع');
        return Sale(
          id: _req<String>(m, 'id', 'عملية بيع'),
          bagId: _req<String>(m, 'bagId', 'عملية بيع'),
          assetCode: code,
          soldGrams: _dec(m, 'soldGrams', 'عملية بيع'),
          grossEgp: _dec(m, 'grossEgp', 'عملية بيع'),
          feesEgp: _dec(m, 'feesEgp', 'عملية بيع'),
          costBasisEgp: _dec(m, 'costBasisEgp', 'عملية بيع'),
          realizedProfitEgp: _dec(m, 'realizedProfitEgp', 'عملية بيع'),
          soldAt: _time(m, 'soldAt', 'عملية بيع'),
        );
      }(),
  ];
  final alerts = <AlertRule>[
    for (final m in _list(payload, 'alerts'))
      () {
        final code = _req<String>(m, 'assetCode', 'تنبيه');
        knownAsset(code, 'تنبيه');
        T? en<T extends Enum>(List<T> values, String k) {
          final v = m[k];
          if (v == null) return null;
          for (final e in values) {
            if (e.name == v) return e;
          }
          throw BackupFormatException('الملف تالف: قيمة «$k» غير معروفة في تنبيه');
        }

        Decimal? optDec(String k) => m[k] == null ? null : _dec(m, k, 'تنبيه');
        return AlertRule(
          id: _req<String>(m, 'id', 'تنبيه'),
          assetCode: code,
          kind: en(AlertKind.values, 'kind') ?? (throw const BackupFormatException('الملف تالف: نوع التنبيه ناقص')),
          direction: en(AlertDirection.values, 'direction'),
          thresholdEgp: optDec('thresholdEgp'),
          changePct: optDec('changePct'),
          basis: en(AlertBasis.values, 'basis') ?? AlertBasis.raw,
          cooldownMin: _req<int>(m, 'cooldownMin', 'تنبيه'),
          active: _req<bool>(m, 'active', 'تنبيه'),
          lastTriggeredAt: m['lastTriggeredAt'] == null ? null : _time(m, 'lastTriggeredAt', 'تنبيه'),
        );
      }(),
  ];
  // ===== حدود المعنى (بعد فحص النوع) =====
  final seenB = <String>{}, seenG = <String>{}, seenS = <String>{}, seenA = <String>{}, seenZ = <String>{};
  for (final n in [bags.length, goals.length, sales.length, alerts.length]) {
    if (n > kBackupMaxPerList) throw _bad('عدد عناصر أكبر من المعقول');
  }
  if (alerts.length > kBackupMaxAlerts) throw _bad('عدد التنبيهات أكبر من الحد ($kBackupMaxAlerts)');
  for (final b in bags) {
    _idOk(b.id, 'قطعة', seenB);
    _money(b.weightGrams, 'وزن القطعة', positive: true);
    _money(b.paidEgpPerGram, 'سعر الشراء');
    _money(b.makingPaidEgp, 'المصنعية');
    if (b.note.length > 2000) throw _bad('ملاحظة طويلة جدًا');
  }
  for (final g in goals) {
    _idOk(g.id, 'هدف', seenG);
    _money(g.targetGrams, 'وزن الهدف', positive: true);
    if (g.name.length > 200) throw _bad('اسم هدف طويل جدًا');
    final c = g.assetCode;
    if (c != null && !c.startsWith(g.metal)) throw _bad('أصل الهدف لا يطابق المعدن');
  }
  for (final x in sales) {
    _idOk(x.id, 'عملية بيع', seenS);
    if (!_idRe.hasMatch(x.bagId)) throw _bad('معرّف قطعة البيع غير صالح');
    _money(x.soldGrams, 'وزن البيع', positive: true, maxScale: _engineScale);
    _money(x.grossEgp, 'إجمالي البيع', maxScale: _engineScale);
    _money(x.feesEgp, 'رسوم البيع', maxScale: _engineScale);
    _signedMoney(x.costBasisEgp, 'تكلفة البيع');
    _signedMoney(x.realizedProfitEgp, 'ربح البيع');
  }
  for (final a in alerts) {
    _idOk(a.id, 'تنبيه', seenA);
    if (!const {15, 30, 60, 1440}.contains(a.cooldownMin)) throw _bad('مدة تهدئة التنبيه غير مسموحة');
    final t = a.thresholdEgp, cp = a.changePct;
    if (t != null) _money(t, 'حد التنبيه', positive: true);
    if (cp != null && (cp <= Decimal.zero || cp > Decimal.fromInt(50) || cp.scale > 4)) throw _bad('نسبة التغير خارج المدى');
    if (a.kind == AlertKind.threshold && (t == null || a.direction == null)) throw _bad('تنبيه سعر ناقص');
    if (a.kind != AlertKind.threshold && cp == null) throw _bad('تنبيه نسبة ناقص');
  }
  final hasZakat = version >= 2;
  final zakat = <ZakatRecord>[
    if (hasZakat)
      for (final m in _list(payload, 'zakatRecords'))
        () {
          final json = _req<String>(m, 'reportJson', 'سجل زكاة');
          if (!zakatReportWithinCaps(json)) {
            throw const BackupFormatException('الملف تالف: سجل زكاة أكبر من الحد المسموح');
          }
          try {
            ZakatReportData.decode(json);
          } on FormatException {
            throw const BackupFormatException('الملف تالف: سجل زكاة غير صالح');
          }
          return ZakatRecord(
            id: _req<String>(m, 'id', 'سجل زكاة'),
            savedAt: _time(m, 'savedAt', 'سجل زكاة'),
            dueText: _req<String>(m, 'dueText', 'سجل زكاة'),
            reached: _req<bool>(m, 'reached', 'سجل زكاة'),
            reportJson: json,
          );
        }(),
  ];
  for (final z in zakat) {
    _idOk(z.id, 'سجل زكاة', seenZ);
  }
  return BackupFile(
    createdAt: created,
    snapshot: BackupSnapshot(
        bags: bags, goals: goals, sales: sales, alerts: alerts, zakatRecords: zakat, hasZakatRecords: hasZakat),
  );
}

/// يقرأ لقطة من القواعد المحلية الحالية.
BackupSnapshot readSnapshot(PortfolioDb portfolio) {
  final alerts = AlertsDb.sharingConnection(portfolio.connection, ownerId: portfolio.ownerId);
  return BackupSnapshot(
    bags: portfolio.loadAll(),
    goals: portfolio.loadGoals(),
    sales: portfolio.loadSales(),
    alerts: alerts.loadRules(),
    zakatRecords: portfolio.loadZakatRecords(),
  );
}

/// معاينة الأثر قبل أي كتابة (لا استبدال صامت).
RestorePreview previewRestore(BackupSnapshot current, BackupSnapshot incoming) {
  final added = <String, int>{};
  final same = <String, int>{};
  final conflicts = <String, int>{};
  final removed = <String, int>{};

  void tally<T>(String name, List<T> cur, List<T> inc, String Function(T) id, Map<String, Object?> Function(T) js) {
    final curById = {for (final c in cur) id(c): jsonEncode(js(c))};
    final incIds = <String>{};
    var a = 0, s = 0, c = 0;
    for (final i in inc) {
      incIds.add(id(i));
      final existing = curById[id(i)];
      if (existing == null) {
        a++;
      } else if (existing == jsonEncode(js(i))) {
        s++;
      } else {
        c++;
      }
    }
    added[name] = a;
    same[name] = s;
    conflicts[name] = c;
    removed[name] = curById.keys.where((k) => !incIds.contains(k)).length;
  }

  tally<Bag>('bags', current.bags, incoming.bags, (b) => b.id, _bagJson);
  tally<Goal>('goals', current.goals, incoming.goals, (g) => g.id, _goalJson);
  tally<Sale>('sales', current.sales, incoming.sales, (s) => s.id, _saleJson);
  tally<AlertRule>('alerts', current.alerts, incoming.alerts, (a) => a.id, _alertJson);
  if (incoming.hasZakatRecords) {
    tally<ZakatRecord>('zakatRecords', current.zakatRecords, incoming.zakatRecords, (r) => r.id, _zakatJson);
  }
  return RestorePreview(added: added, same: same, conflicts: conflicts, removedOnReplace: removed);
}

/// يطبق الاستعادة **ذريًّا**: كل الكتابات (المحفظة والأهداف والمبيعات والتنبيهات) في معاملة واحدة
/// على اتصال واحد. أي فشل في أي نقطة يُرجع القاعدة كما كانت تمامًا ويُعاد رمي الاستثناء.
/// الدمج: يضيف الناقص فقط ويُبقي المحلي عند التعارض. الاستبدال: يطابق الملف.
/// الاستعادة لا تُشغّل أي منطق بيع أو تنبيه: السجلات تُدرج كما هي.
void applyRestore(PortfolioDb portfolio, BackupSnapshot incoming, RestoreMode mode) {
  final alerts = AlertsDb.sharingConnection(portfolio.connection, ownerId: portfolio.ownerId);
  portfolio.transaction(() {
    if (mode == RestoreMode.replace) {
      for (final b in portfolio.loadAll()) {
        portfolio.remove(b.id);
      }
      for (final g in portfolio.loadGoals()) {
        portfolio.removeGoal(g.id);
      }
      portfolio.removeAllSales();
      for (final r in alerts.loadRules()) {
        alerts.removeRule(r.id);
      }
      for (final b in incoming.bags) {
        portfolio.upsert(b);
      }
      for (final g in incoming.goals) {
        portfolio.upsertGoal(g);
      }
      for (final s in incoming.sales) {
        portfolio.restoreSale(s);
      }
      for (final a in incoming.alerts) {
        alerts.upsertRule(a);
      }
      if (incoming.hasZakatRecords) {
        portfolio.removeAllZakatRecords();
        for (final r in incoming.zakatRecords) {
          portfolio.insertZakatRecord(r);
        }
      }
      return;
    }
    final bagIds = portfolio.loadAll().map((b) => b.id).toSet();
    final goalIds = portfolio.loadGoals().map((g) => g.id).toSet();
    final ruleIds = alerts.loadRules().map((r) => r.id).toSet();
    // سقف مشترك قبل أي كتابة: المحلي + الجديد غير المكرر. لا اقتطاع صامت ولا تجاهل؛ الرفض كامل وتبقى القاعدة كما هي.
    final newAlerts = incoming.alerts.where((a) => !ruleIds.contains(a.id)).length;
    if (ruleIds.length + newAlerts > kBackupMaxAlerts) {
      throw BackupFormatException(
          'الدمج هيعدّي الحد الأقصى ($kBackupMaxAlerts تنبيه): عندك ${ruleIds.length} وجديد $newAlerts. امسح تنبيهات أو استخدم الاستبدال');
    }
    for (final b in incoming.bags) {
      if (!bagIds.contains(b.id)) portfolio.upsert(b);
    }
    for (final g in incoming.goals) {
      if (!goalIds.contains(g.id)) portfolio.upsertGoal(g);
    }
    for (final s in incoming.sales) {
      portfolio.restoreSale(s);
    }
    for (final a in incoming.alerts) {
      if (!ruleIds.contains(a.id)) alerts.upsertRule(a);
    }
    final zakatIds = portfolio.loadZakatRecords().map((r) => r.id).toSet();
    for (final r in incoming.zakatRecords) {
      if (!zakatIds.contains(r.id)) portfolio.insertZakatRecord(r);
    }
  });
}


/// نتيجة محاولة الاستعادة كما تُعرف فعلًا، لا كما يُفترض.
enum RestoreResult {
  /// نجحت وثُبّتت.
  applied,

  /// فشلت والقاعدة مطابقة تمامًا لما قبل المحاولة (تراجع مؤكد بالمقارنة).
  rolledBack,

  /// فشلت ولا يمكن الجزم بالحالة (تعذرت القراءة أو تغيّرت القاعدة): لا تُعاد المحاولة تلقائيًّا.
  unknown,
}

/// يطبق الاستعادة ويفرّق بين التراجع المؤكد والنتيجة المجهولة. لا إعادة محاولة هنا أبدًا.
RestoreResult tryApplyRestore(PortfolioDb portfolio, BackupSnapshot incoming, RestoreMode mode) {
  String? before;
  try {
    before = dbFingerprint(portfolio.connection);
  } catch (_) {
    before = null;
  }
  try {
    applyRestore(portfolio, incoming, mode);
    return RestoreResult.applied;
  } catch (_) {
    if (before == null) return RestoreResult.unknown;
    try {
      final after = dbFingerprint(portfolio.connection);
      return after == before ? RestoreResult.rolledBack : RestoreResult.unknown;
    } catch (_) {
      return RestoreResult.unknown;
    }
  }
}


/// بصمة كل جداول القاعدة (كل صف خام، بلا استثناء) لا اللقطة المنطقية وحدها:
/// الاستعادة قد تغيّر جداول أخرى بالمشغّلات (مثل شواهد الحذف للمزامنة) أو أعمدة مثل updated_at.
/// أي فشل في القراءة يرمي، فيصير الناتج «مجهول» ولا يُدّعى تراجع.
String dbFingerprint(Database db) {
  final names = [
    for (final r in db.select("SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")) r['name'] as String,
  ]..sort();
  final out = <String, List<String>>{};
  for (final n in names) {
    final rows = [for (final r in db.select('SELECT * FROM "$n"')) jsonEncode(r.values.map((v) => v is List<int> ? base64Encode(v) : v).toList())]
      ..sort();
    out[n] = rows;
  }
  return _checksum(out);
}
