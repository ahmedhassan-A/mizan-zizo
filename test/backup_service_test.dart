import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';

/// النسخة الاحتياطية المحمولة (12.6أ، القناة 1): دورة كاملة، تلف، معاينة، دمج، استبدال.
String sha256Hex(String s) => sha256.convert(utf8.encode(s)).toString();

void main() {
  late PortfolioDb pf;
  late AlertsDb al;
  final now = DateTime.utc(2026, 11, 22, 12);

  Bag bag(String id, String w) => Bag(
        id: id,
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse(w),
        paidEgpPerGram: Decimal.parse('3500.25'),
        makingPaidEgp: Decimal.parse('120'),
        boughtAt: DateTime.utc(2026, 5, 1),
        note: 'هدية',
      );

  void seed() {
    pf.upsert(bag('b1', '50'));
    pf.upsert(bag('b2', '10.5'));
    pf.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('200'), name: 'جهاز'));
    pf.applySale(
      Sale(
        id: 's1',
        bagId: 'b1',
        assetCode: 'GOLD_21',
        soldGrams: Decimal.parse('20'),
        grossEgp: Decimal.parse('72000'),
        feesEgp: Decimal.zero,
        costBasisEgp: Decimal.parse('70005'),
        realizedProfitEgp: Decimal.parse('1995'),
        soldAt: DateTime.utc(2026, 9, 1),
      ),
      remainingGrams: Decimal.parse('30'),
    );
    al.upsertRule(AlertRule(
      id: 'a1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('3000'),
    ));
  }

  setUp(() {
    pf = PortfolioDb.openAt(':memory:');
    al = AlertsDb.sharingConnection(pf.connection);
  });
  tearDown(() {
    pf.close();
  });

  test('دورة كاملة: نسخ ثم استبدال على قاعدة فارغة يعيد كل شيء حرفيًّا', () {
    seed();
    final text = encodeBackup(readSnapshot(pf), now: now);
    final file = decodeBackup(text);
    expect(file.createdAt, now);

    final pf2 = PortfolioDb.openAt(':memory:');
    final al2 = AlertsDb.sharingConnection(pf2.connection);
    applyRestore(pf2, file.snapshot, RestoreMode.replace);
    expect(pf2.loadAll().map((b) => '${b.id}:${b.weightGrams}:${b.paidEgpPerGram}:${b.makingPaidEgp}:${b.note}').toSet(),
        pf.loadAll().map((b) => '${b.id}:${b.weightGrams}:${b.paidEgpPerGram}:${b.makingPaidEgp}:${b.note}').toSet());
    expect(pf2.loadAll().firstWhere((b) => b.id == 'b1').weightGrams, Decimal.parse('30')); // بعد البيع لا يتغير
    expect(pf2.loadSales().single.realizedProfitEgp, Decimal.parse('1995'));
    expect(pf2.loadGoals().single.name, 'جهاز');
    expect(al2.loadRules().single.thresholdEgp, Decimal.parse('3000'));
    // إعادة ترميز المستعاد تعطي نفس البصمة.
    expect(jsonDecode(encodeBackup(readSnapshot(pf2), now: now))['checksum'], jsonDecode(text)['checksum']);
    pf2.close();
  });

  test('الملف يخلو من أي أسرار: مفاتيح القائمة البيضاء فقط', () {
    seed();
    final root = jsonDecode(encodeBackup(readSnapshot(pf), now: now)) as Map<String, dynamic>;
    expect(root.keys.toSet(), {'format', 'formatVersion', 'createdAt', 'counts', 'checksum', 'payload'});
    expect((root['payload'] as Map).keys.toSet(), {'bags', 'goals', 'sales', 'alerts', 'zakatRecords'});
    final raw = jsonEncode(root).toLowerCase();
    for (final w in ['password', 'token', 'session', 'secret', 'pin', 'owner']) {
      expect(raw.contains('"$w'), isFalse, reason: w);
    }
  });

  test('ملف تالف أو معدّل أو من إصدار أحدث أو غريب يُرفض برسالة ولا يمس البيانات', () {
    seed();
    final text = encodeBackup(readSnapshot(pf), now: now);
    expect(() => decodeBackup('not json'), throwsA(isA<BackupFormatException>()));
    expect(() => decodeBackup('{"a":1}'), throwsA(isA<BackupFormatException>()));
    expect(() => decodeBackup(text.substring(0, text.length ~/ 2)), throwsA(isA<BackupFormatException>()));
    // تعديل رقم داخل الحمولة يكسر البصمة.
    expect(() => decodeBackup(text.replaceFirst('"30"', '"31"').replaceFirst('"50"', '"51"').replaceFirst('"10.5"', '"11.5"')),
        throwsA(isA<BackupFormatException>()));
    final newer = (jsonDecode(text) as Map<String, dynamic>)..['formatVersion'] = 99;
    expect(() => decodeBackup(jsonEncode(newer)), throwsA(isA<BackupFormatException>()));
    // كود أصل غير معروف مع بصمة صحيحة.
    final m = jsonDecode(text) as Map<String, dynamic>;
    ((m['payload'] as Map)['bags'] as List)[0]['assetCode'] = 'NOPE';
    final payload = m['payload'];
    m['checksum'] = sha256Hex(jsonEncode(payload));
    expect(() => decodeBackup(jsonEncode(m)), throwsA(isA<BackupFormatException>()));
    expect(pf.loadAll().length, 2);
  });

  test('المعاينة: مضاف ومطابق ومتعارض وما سيُحذف عند الاستبدال، بلا كتابة', () {
    seed();
    final incoming = decodeBackup(encodeBackup(readSnapshot(pf), now: now)).snapshot;
    pf.upsert(bag('b2', '99')); // تعارض: نفس المعرف بمحتوى مختلف
    pf.upsert(bag('b3', '1')); // محلي فقط
    final pv = previewRestore(readSnapshot(pf), incoming);
    expect(pv.same['bags'], 1); // b1 مطابق
    expect(pv.conflicts['bags'], 1); // b2
    expect(pv.added['bags'], 0);
    expect(pv.removedOnReplace['bags'], 1); // b3
    expect(pf.loadAll().length, 3);
  });

  test('الدمج يضيف الناقص ويُبقي المحلي عند التعارض ولا يكرر', () {
    seed();
    final incoming = decodeBackup(encodeBackup(readSnapshot(pf), now: now)).snapshot;
    pf.remove('b1');
    pf.upsert(bag('b2', '99'));
    applyRestore(pf, incoming, RestoreMode.merge);
    final bags = {for (final b in pf.loadAll()) b.id: b.weightGrams.toString()};
    expect(bags.keys.toSet(), {'b1', 'b2'});
    expect(bags['b2'], '99'); // المحلي باقٍ
    expect(bags['b1'], '30'); // أُضيف من الملف
    applyRestore(pf, incoming, RestoreMode.merge); // مرة ثانية: لا تكرار
    expect(pf.loadAll().length, 2);
    expect(pf.loadSales().length, 1);
    expect(al.loadRules().length, 1);
  });

  group('استعادة ذرية: أي فشل يترك القاعدة كما كانت', () {
    String dump() => jsonEncode(jsonDecode(encodeBackup(readSnapshot(pf), now: now))['payload']);

    BackupSnapshot poisoned({required bool badAlert}) => BackupSnapshot(
          bags: [bag('n1', '5'), if (!badAlert) bag('bad', '0')], // وزن 0 يخالف قيد CHECK
          goals: [Goal(id: 'ng', metal: 'GOLD', targetGrams: Decimal.parse('10'), name: 'جديد')],
          sales: const [],
          alerts: [
            AlertRule(
              id: 'na',
              assetCode: 'GOLD_21',
              kind: AlertKind.threshold,
              direction: AlertDirection.above,
              thresholdEgp: Decimal.parse('1'),
              cooldownMin: badAlert ? 7 : 60, // 7 يخالف قيد التهدئة (آخر كتابة في التسلسل)
            ),
          ],
        );

    for (final mode in RestoreMode.values) {
      test('فشل في المحفظة وسط ${mode.name}: لا شيء يتغير ولا تنبيه ولا هدف جزئي', () {
        seed();
        final before = dump();
        expect(() => applyRestore(pf, poisoned(badAlert: false), mode), throwsA(anything));
        expect(dump(), before);
        expect(pf.connection.autocommit, isTrue); // لا معاملة معلقة
      });

      test('فشل في التنبيهات (آخر كتابة) وسط ${mode.name}: المحفظة والأهداف والمبيعات سليمة', () {
        seed();
        final before = dump();
        expect(() => applyRestore(pf, poisoned(badAlert: true), mode), throwsA(anything));
        expect(dump(), before);
        expect(pf.loadAll().length, 2);
        expect(pf.loadSales().length, 1);
        expect(pf.loadGoals().single.id, 'g1');
        expect(al.loadRules().single.id, 'a1');
      });
    }

    test('بعد فشل تنجح استعادة سليمة (لا حالة عالقة)', () {
      seed();
      final good = decodeBackup(encodeBackup(readSnapshot(pf), now: now)).snapshot;
      expect(() => applyRestore(pf, poisoned(badAlert: true), RestoreMode.replace), throwsA(anything));
      applyRestore(pf, good, RestoreMode.replace);
      expect(pf.loadAll().length, 2);
    });

    test('tryApplyRestore: تراجع مؤكد، نتيجة مجهولة عند تعذر التحقق، نجاح عادي، ولا إعادة محاولة', () {
      seed();
      final before = dump();
      expect(tryApplyRestore(pf, poisoned(badAlert: true), RestoreMode.replace), RestoreResult.rolledBack);
      expect(dump(), before);
      final good = decodeBackup(encodeBackup(readSnapshot(pf), now: now)).snapshot;
      expect(tryApplyRestore(pf, good, RestoreMode.merge), RestoreResult.applied);
      pf.connection.close(); // لا نستطيع قراءة الحالة بعد الفشل: لا ندّعي تراجعًا
      expect(tryApplyRestore(pf, good, RestoreMode.replace), RestoreResult.unknown);
    });

    test('بصمة التراجع تغطي كل الجداول: جدول جانبي وupdated_at يغيّران البصمة', () {
      seed();
      final a = dbFingerprint(pf.connection);
      expect(dbFingerprint(pf.connection), a);
      pf.connection.execute('CREATE TABLE sync_tombstones_probe (id TEXT)');
      final withTable = dbFingerprint(pf.connection);
      expect(withTable, isNot(a));
      pf.connection.execute("INSERT INTO sync_tombstones_probe VALUES ('x')");
      expect(dbFingerprint(pf.connection), isNot(withTable));
      final b = dbFingerprint(pf.connection);
      pf.connection.execute("UPDATE bags SET updated_at = '2000-01-01T00:00:00.000Z'");
      expect(dbFingerprint(pf.connection), isNot(b));
    });
  });
}
