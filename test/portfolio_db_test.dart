import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late PortfolioDb db;

  setUp(() => db = PortfolioDb.openAt(':memory:'));
  tearDown(() => db.close());

  Bag bag(String id, {String weight = '21.5', int karat = 21, String paid = '3600.75'}) => Bag(
        id: id,
        weightGrams: Decimal.parse(weight),
        karat: karat,
        paidEgpPerGram: Decimal.parse(paid),
        boughtAt: DateTime.utc(2026, 11, 1),
      );

  test('حفظ واسترجاع بلا فقد دقة عشرية', () {
    db.upsert(bag('b1', weight: '21.5', paid: '3600.75'));
    db.upsert(bag('b2', weight: '10', karat: 24, paid: '4180'));
    final all = db.loadAll();
    expect(all.length, 2);
    final b1 = all.firstWhere((b) => b.id == 'b1');
    expect(b1.weightGrams, Decimal.parse('21.5'));
    expect(b1.paidEgpPerGram, Decimal.parse('3600.75'));
    expect(b1.pureGrams.toString(), startsWith('18.8125'));
  });

  test('upsert يحدث نفس المعرف ولا يكرره', () {
    db.upsert(bag('b1', weight: '5'));
    db.upsert(bag('b1', weight: '7.25'));
    expect(db.count, 1);
    expect(db.loadAll().single.weightGrams, Decimal.parse('7.25'));
  });

  test('قيد السلامة يرفض وزنًا سالبًا أو صفرًا ويرجع المعاملة', () {
    expect(() => db.upsert(bag('bad', weight: '0')), throwsA(isA<SqliteException>()));
    expect(() => db.upsert(bag('bad2', weight: '-3')), throwsA(isA<SqliteException>()));
    expect(db.count, 0); // رُجعت المعاملة، لم يُكتب شيء جزئي
  });

  test('قيد السلامة يرفض عيارًا غير معروف', () {
    expect(() => db.upsert(bag('bad', karat: 20)), throwsA(isA<SqliteException>()));
  });

  test('الحذف يخبر إن كان المعرف موجودًا', () {
    db.upsert(bag('b1'));
    expect(db.remove('b1'), isTrue);
    expect(db.remove('b1'), isFalse);
    expect(db.count, 0);
  });

  test('فارغ افتراضيًّا', () {
    expect(db.loadAll(), isEmpty);
    expect(db.count, 0);
  });
}
