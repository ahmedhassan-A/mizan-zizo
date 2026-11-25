import 'package:decimal/decimal.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';

/// بيانات حتمية: [bags] شنط، [sales] مبيعات، [goals] أهدافًا، [fired] تنبيهات منها [unread] غير مقروءة.
PortfolioDb seedDb({required int bags, required int sales, required int goals}) {
  final db = PortfolioDb.openAt(':memory:');
  for (var i = 0; i < bags; i++) {
    db.upsert(Bag(
      id: 'b$i',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('10'),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.zero,
      boughtAt: DateTime.utc(2026, 10, 1),
      note: '',
    ));
  }
  for (var i = 0; i < goals; i++) {
    db.upsertGoal(Goal(id: 'g$i', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'g$i'));
  }
  for (var i = 0; i < sales; i++) {
    db.restoreSale(Sale(
      id: 's$i',
      bagId: 'b0',
      assetCode: 'GOLD_21',
      soldGrams: Decimal.one,
      grossEgp: Decimal.parse('3500'),
      feesEgp: Decimal.zero,
      costBasisEgp: Decimal.parse('3000'),
      realizedProfitEgp: Decimal.parse('500'),
      soldAt: DateTime.utc(2026, 11, 1),
    ));
  }
  return db;
}

List<AlertEvent> seedEvents({required int fired, required int unread}) => [
      for (var i = 0; i < fired; i++)
        AlertEvent(id: 'e$i', alertId: 'a', priceEgp: Decimal.parse('1'), firedAt: DateTime.utc(2026, 11, 1), read: i >= unread),
    ];

/// نص القيمة في الصف ذي العنوان [label] (الصف = عمود: عنوان ثم قيمة).
String valueOfRow(WidgetTester t, String label) {
  final col = find.ancestor(of: find.text(label, skipOffstage: false), matching: find.byType(Column)).first;
  final texts = find.descendant(of: col, matching: find.byType(Text), skipOffstage: false).evaluate().map((e) => (e.widget as Text).data).toList();
  expect(texts.first, label);
  return texts[1]!;
}

/// قيمة صف مفتاح (Row: اسم ثم شغّال/مقفول).
String valueOfFlag(WidgetTester t, String label) {
  final row = find.ancestor(of: find.text(label, skipOffstage: false), matching: find.byType(Row)).first;
  final texts = find.descendant(of: row, matching: find.byType(Text), skipOffstage: false).evaluate().map((e) => (e.widget as Text).data).toList();
  expect(texts.first, label);
  return texts[1]!;
}
