import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:decimal/decimal.dart';

import '../core/assets/catalog.dart';
import '../core/ui_lang.dart';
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
      throw BackupFormatException(tr('في سجل زكاة قديم أكبر من الحد المسموح، فالنسخة مااتعملتش عشان ماتبقاش ملف مش هيتفتح. بياناتك سليمة على جهازك. ماتمسحش سجلات الزكاة؛ لسه مفيش حل تلقائي لنسخة فيها السجل ده.',
          'An old zakat record is over the size limit, so the backup was not made (it would not be restorable). Your data is intact on this device. Do not delete zakat records; there is no automatic fix yet for a backup containing this record.'));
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
  if (v is! T) throw BackupFormatException(tr('الملف تالف: الحقل «$k» ناقص أو غلط في $where', 'Corrupt file: the field "$k" is missing or wrong in $where'));
  return v;
}

Decimal _dec(Map<String, dynamic> m, String k, String where) {
  final v = _req<String>(m, k, where);
  final d = Decimal.tryParse(v);
  if (d == null) throw BackupFormatException(tr('الملف تالف: القيمة «$k» مش رقم في $where', 'Corrupt file: the value "$k" is not a number in $where'));
  return d;
}

DateTime _time(Map<String, dynamic> m, String k, String where) {
  final v = DateTime.tryParse(_req<String>(m, k, where));
  if (v == null) throw BackupFormatException(tr('الملف تالف: التاريخ «$k» غلط في $where', 'Corrupt file: the date "$k" is invalid in $where'));
  return v;
}

List<Map<String, dynamic>> _list(Map<String, dynamic> payload, String k) {
  final v = payload[k];
  if (v is! List) throw BackupFormatException(tr('الملف تالف: القسم «$k» ناقص', 'Corrupt file: the section "$k" is missing'));
  return [
    for (final e in v)
      if (e is Map<String, dynamic>) e else throw BackupFormatException(tr('الملف تالف: عنصر غلط في «$k»', 'Corrupt file: bad element in "$k"')),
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

BackupFormatException _bad(String whyLocalized) =>
    BackupFormatException(tr('الملف مرفوض: $whyLocalized', 'File rejected: $whyLocalized'));

void _idOk(String id, String where, Set<String> seen) {
  if (!_idRe.hasMatch(id)) throw _bad(tr('معرّف غير صالح في $where', 'invalid id in $where'));
  if (!seen.add(id)) throw _bad(tr('معرّف مكرر في $where', 'duplicate id in $where'));
}

/// حدود مثل قيود الخادم (numeric(18,6) وCHECK): ما يُرفض هنا كان سيعطّل المزامنة كلها لاحقًا (الدفع كله أو لا شيء).
void _money(Decimal d, String what, {bool positive = false, int maxScale = 6}) {
  if (d.scale > maxScale) throw _bad(tr('$what بدقة أكبر من المسموح', '$what has more decimal places than allowed'));
  if (d.abs() >= _maxMoney) throw _bad(tr('$what أكبر من المعقول', '$what is unreasonably large'));
  if (positive ? d <= Decimal.zero : d < Decimal.zero) throw _bad(tr('$what سالب أو صفر', '$what is negative or zero'));
}

void _signedMoney(Decimal d, String what) {
  if (d.scale > _engineScale || d.abs() >= _maxMoney) throw _bad(tr('$what خارج المعقول', '$what is out of range'));
}

/// يقرأ الملف ويتحقق من هويته وإصداره وبصمته وحقوله. أي خلل يرمي [BackupFormatException]
/// برسالة بالعامية ولا يُعدّل أي بيانات.
BackupFile decodeBackup(String text) {
  if (text.length > kBackupMaxChars) throw _bad(tr('الملف أكبر من المعقول', 'the file is unreasonably large'));
  final Object? root;
  try {
    root = jsonDecode(text);
  } on FormatException {
    throw BackupFormatException(tr('الملف ده مش نسخة احتياطية من ميزان أو ناقص.', 'This file is not a Mizan backup, or it is incomplete.'));
  }
  if (root is! Map<String, dynamic> || root['format'] != kBackupFormat) {
    throw BackupFormatException(tr('الملف ده مش نسخة احتياطية من ميزان.', 'This file is not a Mizan backup.'));
  }
  final version = root['formatVersion'];
  if (version is! int || version < 1) throw BackupFormatException(tr('إصدار الملف غير معروف.', 'Unknown file version.'));
  if (version > kBackupFormatVersion) {
    throw BackupFormatException(tr('الملف ده من إصدار أحدث من التطبيق. حدّث التطبيق الأول.', 'This file is from a newer app version. Update the app first.'));
  }
  final payload = root['payload'];
  if (payload is! Map<String, dynamic>) throw BackupFormatException(tr('الملف تالف: مفيش بيانات.', 'Corrupt file: no data.'));
  if (root['checksum'] != _checksum(payload)) {
    throw BackupFormatException(tr('الملف تالف أو اتعدّل: بصمة التحقق مش مطابقة.', 'Corrupt or modified file: checksum mismatch.'));
  }
  final created = _time(root.cast<String, dynamic>(), 'createdAt', tr('الملف', 'the file'));

  void knownAsset(String code, String where) {
    if (!kAssetByCode.containsKey(code)) throw BackupFormatException(tr('كود أصل غير معروف «$code» في $where', 'Unknown asset code "$code" in $where'));
  }

  final bags = <Bag>[
    for (final m in _list(payload, 'bags'))
      () {
        final code = _req<String>(m, 'assetCode', tr('قطعة', 'piece'));
        knownAsset(code, tr('قطعة', 'piece'));
        return Bag(
          id: _req<String>(m, 'id', tr('قطعة', 'piece')),
          assetCode: code,
          weightGrams: _dec(m, 'weightGrams', tr('قطعة', 'piece')),
          paidEgpPerGram: _dec(m, 'paidEgpPerGram', tr('قطعة', 'piece')),
          makingPaidEgp: _dec(m, 'makingPaidEgp', tr('قطعة', 'piece')),
          boughtAt: _time(m, 'boughtAt', tr('قطعة', 'piece')),
          note: _req<String>(m, 'note', tr('قطعة', 'piece')),
        );
      }(),
  ];
  final goals = <Goal>[
    for (final m in _list(payload, 'goals'))
      Goal(
        id: _req<String>(m, 'id', tr('هدف', 'goal')),
        metal: () {
          final metal = _req<String>(m, 'metal', tr('هدف', 'goal'));
          if (metal != 'GOLD' && metal != 'SILVER') throw BackupFormatException(tr('الملف تالف: معدن الهدف غير معروف', 'Corrupt file: unknown goal metal'));
          return metal;
        }(),
        targetGrams: _dec(m, 'targetGrams', tr('هدف', 'goal')),
        name: _req<String>(m, 'name', tr('هدف', 'goal')),
        assetCode: () {
          final code = m['assetCode'];
          if (code == null) return null;
          if (code is! String) throw BackupFormatException(tr('الملف تالف: أصل الهدف غير صالح', 'Corrupt file: invalid goal asset'));
          knownAsset(code, tr('هدف', 'goal'));
          return code;
        }(),
      ),
  ];
  final sales = <Sale>[
    for (final m in _list(payload, 'sales'))
      () {
        final code = _req<String>(m, 'assetCode', tr('عملية بيع', 'sale'));
        knownAsset(code, tr('عملية بيع', 'sale'));
        return Sale(
          id: _req<String>(m, 'id', tr('عملية بيع', 'sale')),
          bagId: _req<String>(m, 'bagId', tr('عملية بيع', 'sale')),
          assetCode: code,
          soldGrams: _dec(m, 'soldGrams', tr('عملية بيع', 'sale')),
          grossEgp: _dec(m, 'grossEgp', tr('عملية بيع', 'sale')),
          feesEgp: _dec(m, 'feesEgp', tr('عملية بيع', 'sale')),
          costBasisEgp: _dec(m, 'costBasisEgp', tr('عملية بيع', 'sale')),
          realizedProfitEgp: _dec(m, 'realizedProfitEgp', tr('عملية بيع', 'sale')),
          soldAt: _time(m, 'soldAt', tr('عملية بيع', 'sale')),
        );
      }(),
  ];
  final alerts = <AlertRule>[
    for (final m in _list(payload, 'alerts'))
      () {
        final code = _req<String>(m, 'assetCode', tr('تنبيه', 'alert'));
        knownAsset(code, tr('تنبيه', 'alert'));
        T? en<T extends Enum>(List<T> values, String k) {
          final v = m[k];
          if (v == null) return null;
          for (final e in values) {
            if (e.name == v) return e;
          }
          throw BackupFormatException(tr('الملف تالف: قيمة «$k» غير معروفة في تنبيه', 'Corrupt file: unknown value "$k" in the alert'));
        }

        Decimal? optDec(String k) => m[k] == null ? null : _dec(m, k, tr('تنبيه', 'alert'));
        return AlertRule(
          id: _req<String>(m, 'id', tr('تنبيه', 'alert')),
          assetCode: code,
          kind: en(AlertKind.values, 'kind') ?? (throw BackupFormatException(tr('الملف تالف: نوع التنبيه ناقص', 'Corrupt file: alert kind is missing'))),
          direction: en(AlertDirection.values, 'direction'),
          thresholdEgp: optDec('thresholdEgp'),
          changePct: optDec('changePct'),
          basis: en(AlertBasis.values, 'basis') ?? AlertBasis.raw,
          cooldownMin: _req<int>(m, 'cooldownMin', tr('تنبيه', 'alert')),
          active: _req<bool>(m, 'active', tr('تنبيه', 'alert')),
          lastTriggeredAt: m['lastTriggeredAt'] == null ? null : _time(m, 'lastTriggeredAt', tr('تنبيه', 'alert')),
        );
      }(),
  ];
  // ===== حدود المعنى (بعد فحص النوع) =====
  final seenB = <String>{}, seenG = <String>{}, seenS = <String>{}, seenA = <String>{}, seenZ = <String>{};
  for (final n in [bags.length, goals.length, sales.length, alerts.length]) {
    if (n > kBackupMaxPerList) throw _bad(tr('عدد عناصر أكبر من المعقول', 'unreasonably many items'));
  }
  if (alerts.length > kBackupMaxAlerts) throw _bad(tr('عدد التنبيهات أكبر من الحد ($kBackupMaxAlerts)', 'more alerts than the limit ($kBackupMaxAlerts)'));
  for (final b in bags) {
    _idOk(b.id, tr('قطعة', 'piece'), seenB);
    _money(b.weightGrams, tr('وزن القطعة', 'piece weight'), positive: true);
    _money(b.paidEgpPerGram, tr('سعر الشراء', 'purchase price'));
    _money(b.makingPaidEgp, tr('المصنعية', 'making charge'));
    if (b.note.length > 2000) throw _bad(tr('ملاحظة طويلة جدًا', 'note too long'));
  }
  for (final g in goals) {
    _idOk(g.id, tr('هدف', 'goal'), seenG);
    _money(g.targetGrams, tr('وزن الهدف', 'goal weight'), positive: true);
    if (g.name.length > 200) throw _bad(tr('اسم هدف طويل جدًا', 'goal name too long'));
    final c = g.assetCode;
    if (c != null && !c.startsWith(g.metal)) throw _bad(tr('أصل الهدف لا يطابق المعدن', 'goal asset does not match its metal'));
  }
  for (final x in sales) {
    _idOk(x.id, tr('عملية بيع', 'sale'), seenS);
    if (!_idRe.hasMatch(x.bagId)) throw _bad(tr('معرّف قطعة البيع غير صالح', 'invalid piece id on the sale'));
    _money(x.soldGrams, tr('وزن البيع', 'sale weight'), positive: true, maxScale: _engineScale);
    _money(x.grossEgp, tr('إجمالي البيع', 'sale total'), maxScale: _engineScale);
    _money(x.feesEgp, tr('رسوم البيع', 'sale fees'), maxScale: _engineScale);
    _signedMoney(x.costBasisEgp, tr('تكلفة البيع', 'sale cost basis'));
    _signedMoney(x.realizedProfitEgp, tr('ربح البيع', 'sale profit'));
  }
  for (final a in alerts) {
    _idOk(a.id, tr('تنبيه', 'alert'), seenA);
    if (!const {15, 30, 60, 1440}.contains(a.cooldownMin)) throw _bad(tr('مدة تهدئة التنبيه غير مسموحة', 'alert cooldown is not allowed'));
    final t = a.thresholdEgp, cp = a.changePct;
    if (t != null) _money(t, tr('حد التنبيه', 'alert threshold'), positive: true);
    if (cp != null && (cp <= Decimal.zero || cp > Decimal.fromInt(50) || cp.scale > 4)) throw _bad(tr('نسبة التغير خارج المدى', 'change percent out of range'));
    if (a.kind == AlertKind.threshold && (t == null || a.direction == null)) throw _bad(tr('تنبيه سعر ناقص', 'incomplete price alert'));
    if (a.kind != AlertKind.threshold && cp == null) throw _bad(tr('تنبيه نسبة ناقص', 'incomplete percent alert'));
  }
  final hasZakat = version >= 2;
  final zakat = <ZakatRecord>[
    if (hasZakat)
      for (final m in _list(payload, 'zakatRecords'))
        () {
          final json = _req<String>(m, 'reportJson', tr('سجل زكاة', 'zakat record'));
          if (!zakatReportWithinCaps(json)) {
            throw BackupFormatException(tr('الملف تالف: سجل زكاة أكبر من الحد المسموح', 'Corrupt file: zakat record over the allowed limit'));
          }
          try {
            ZakatReportData.decode(json);
          } on FormatException {
            throw BackupFormatException(tr('الملف تالف: سجل زكاة غير صالح', 'Corrupt file: invalid zakat record'));
          }
          return ZakatRecord(
            id: _req<String>(m, 'id', tr('سجل زكاة', 'zakat record')),
            savedAt: _time(m, 'savedAt', tr('سجل زكاة', 'zakat record')),
            dueText: _req<String>(m, 'dueText', tr('سجل زكاة', 'zakat record')),
            reached: _req<bool>(m, 'reached', tr('سجل زكاة', 'zakat record')),
            reportJson: json,
          );
        }(),
  ];
  for (final z in zakat) {
    _idOk(z.id, tr('سجل زكاة', 'zakat record'), seenZ);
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
      throw BackupFormatException(tr('الدمج هيعدّي الحد الأقصى ($kBackupMaxAlerts تنبيه): عندك ${ruleIds.length} وجديد $newAlerts. امسح تنبيهات أو استخدم الاستبدال',
          'Merging would exceed the limit ($kBackupMaxAlerts alerts): you have ${ruleIds.length} and $newAlerts new. Delete some alerts or use replace instead.'));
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
