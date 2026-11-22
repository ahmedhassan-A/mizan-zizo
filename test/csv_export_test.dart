import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/features/wallet/csv_export.dart';

void main() {
  Bag bag({String id = 'b1', String note = ''}) => Bag(
        id: id,
        weightGrams: Decimal.parse('21.5'),
        assetCode: 'GOLD_21',
        paidEgpPerGram: Decimal.parse('3600.75'),
        boughtAt: DateTime.utc(2026, 11, 1),
        note: note,
      );

  test('يبدأ بـ BOM وترويسات إنجليزية', () {
    final out = WalletCsvExport().export([bag()]);
    expect(out.startsWith('﻿id,weight_grams,asset_code,'), isTrue);
  });

  test('يحصن الخلايا ضد حقن المعادلات', () {
    final out = WalletCsvExport().export([bag(note: '=1+1'), bag(id: 'b2', note: '+cmd'), bag(id: 'b3', note: '@SUM(A1)')]);
    final lines = out.split('\n');
    expect(lines[1], contains("'=1+1"));
    expect(lines[2], contains("'+cmd"));
    expect(lines[3], contains("'@SUM(A1)"));
  });

  test('يقتبس الفواصل والعلامات والأسطر', () {
    final out = WalletCsvExport().export([bag(note: 'هدية, "غالية"\nجديدة')]);
    expect(out, contains('"هدية, ""غالية""\nجديدة"'));
  });
}
