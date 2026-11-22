import 'package:decimal/decimal.dart';

import '../../data/portfolio_db.dart';

/// تصدير المحفظة CSV (7.4 بند 7):
/// UTF-8 مع BOM ليفتح في Excel عربيًا بلا تشويه، ترويسات إنجليزية،
/// وحماية من حقن المعادلات بإسقاط أي خلية تبدأ بـ = + - @ أو TAB/CR بإضافة علامة اقتباس مفردة.
class WalletCsvExport {
  static const String bom = '﻿';

  static const List<String> headers = [
    'id',
    'weight_grams',
    'asset_code',
    'paid_egp_per_gram',
    'making_paid_egp',
    'bought_at',
    'note',
  ];

  String export(List<Bag> bags) {
    final sb = StringBuffer(bom)
      ..writeln(headers.join(','));
    for (final b in bags) {
      sb.writeln([
        _cell(b.id),
        _num(b.weightGrams),
        b.assetCode,
        _num(b.paidEgpPerGram),
        _num(b.makingPaidEgp),
        b.boughtAt.toUtc().toIso8601String(),
        _cell(b.note),
      ].join(','));
    }
    return sb.toString();
  }

  String _num(Decimal d) => d.toString();

  /// خلية نصية آمنة: تُقتبس عند الحاجة، وتُحصَّن ضد تنفيذ المعادلات.
  String _cell(String raw) {
    var v = raw;
    if (v.isNotEmpty && const ['=', '+', '-', '@', '\t', '\r'].contains(v[0])) {
      v = "'$v"; // Excel/LibreOffice تعامل النص المبدوء بعلامة اقتباس كنص لا معادلة
    }
    if (v.contains(',') || v.contains('"') || v.contains('\n')) {
      v = '"${v.replaceAll('"', '""')}"';
    }
    return v;
  }
}
