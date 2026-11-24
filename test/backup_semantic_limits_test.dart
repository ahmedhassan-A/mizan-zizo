import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';

/// F6 من المراجعة المستقلة: ملف بنسخة صالحة الشكل وبصمة صحيحة (تُحسب لكل تعديل) لكن بقيم تخالف قيود الخادم أو المعقول
/// يجب أن يُرفض قبل أي كتابة. البصمة غير موثقة، فلا تحمي من التزوير.
String _forge(String base, void Function(Map<String, dynamic> payload) mutate) {
  final root = jsonDecode(base) as Map<String, dynamic>;
  final payload = root['payload'] as Map<String, dynamic>;
  mutate(payload);
  root['checksum'] = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
  return jsonEncode(root);
}

void main() {
  late String good;
  setUp(() {
    final pf = PortfolioDb.openAt(':memory:');
    addTearDown(pf.close);
    final al = AlertsDb.sharingConnection(pf.connection);
    pf.upsert(Bag(
        id: 'b1',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('50'),
        paidEgpPerGram: Decimal.parse('3500'),
        makingPaidEgp: Decimal.zero,
        boughtAt: DateTime.utc(2026, 5, 1),
        note: ''));
    pf.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('200'), name: 'x', assetCode: 'GOLD_21'));
    al.upsertRule(AlertRule(
        id: 'a1', assetCode: 'GOLD_21', kind: AlertKind.threshold, direction: AlertDirection.above, thresholdEgp: Decimal.parse('3000')));
    good = encodeBackup(readSnapshot(pf), now: DateTime.utc(2026, 11, 24));
  });

  test('الملف السليم يمر', () => expect(() => decodeBackup(good), returnsNormally));

  final cases = <String, void Function(Map<String, dynamic>)>{
    'وزن سالب': (p) => (p['bags'] as List)[0]['weightGrams'] = '-5',
    'وزن صفر': (p) => (p['bags'] as List)[0]['weightGrams'] = '0',
    'وزن ضخم': (p) => (p['bags'] as List)[0]['weightGrams'] = '99999999999999',
    'دقة أعلى من 6 خانات': (p) => (p['bags'] as List)[0]['weightGrams'] = '1.1234567',
    'سعر شراء سالب': (p) => (p['bags'] as List)[0]['paidEgpPerGram'] = '-1',
    'معرّف بمسافات/رموز': (p) => (p['bags'] as List)[0]['id'] = 'a b;drop',
    'معرّف طويل': (p) => (p['bags'] as List)[0]['id'] = 'x' * 65,
    'معرّف فارغ': (p) => (p['bags'] as List)[0]['id'] = '',
    'معرّف مكرر': (p) => (p['bags'] as List).add(Map<String, dynamic>.from((p['bags'] as List)[0] as Map)),
    'ملاحظة ضخمة': (p) => (p['bags'] as List)[0]['note'] = 'x' * 2001,
    'هدف بوزن صفر': (p) => (p['goals'] as List)[0]['targetGrams'] = '0',
    'أصل هدف لا يطابق المعدن': (p) => (p['goals'] as List)[0]['assetCode'] = 'SILVER_999',
    'تهدئة 7 دقائق': (p) => (p['alerts'] as List)[0]['cooldownMin'] = 7,
    'حد تنبيه سالب': (p) => (p['alerts'] as List)[0]['thresholdEgp'] = '-1',
    'تنبيه سعر بلا حد': (p) => (p['alerts'] as List)[0]['thresholdEgp'] = null,
    'تنبيهات فوق الحد': (p) {
      final a = (p['alerts'] as List)[0] as Map;
      p['alerts'] = [for (var i = 0; i < kBackupMaxAlerts + 1; i++) {...a, 'id': 'a$i'}];
    },
  };
  cases.forEach((name, m) {
    test('يُرفض: $name', () {
      expect(() => decodeBackup(_forge(good, m)), throwsA(isA<BackupFormatException>()));
    });
  });

  test('بيع: وزن صفر/رسوم سالبة/إجمالي ضخم يُرفض', () {
    Map<String, dynamic> sale() => {
          'id': 's1',
          'bagId': 'b1',
          'assetCode': 'GOLD_21',
          'soldGrams': '1',
          'grossEgp': '100',
          'feesEgp': '0',
          'costBasisEgp': '90',
          'realizedProfitEgp': '10',
          'soldAt': '2026-09-01T00:00:00.000Z',
        };
    expect(() => decodeBackup(_forge(good, (p) => p['sales'] = [sale()])), returnsNormally);
    for (final bad in [
      {'soldGrams': '0'},
      {'feesEgp': '-1'},
      {'grossEgp': '1000000000000'},
      {'bagId': 'a b'},
    ]) {
      expect(() => decodeBackup(_forge(good, (p) => p['sales'] = [sale()..addAll(bad)])), throwsA(isA<BackupFormatException>()), reason: '$bad');
    }
  });

  test('ملف أكبر من الحد يُرفض قبل التحليل', () {
    expect(() => decodeBackup('x' * (kBackupMaxChars + 1)), throwsA(isA<BackupFormatException>()));
  });
}
