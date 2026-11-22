import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart';

import '../core/clock.dart';
import '../pricing/models.dart';
import 'price_history.dart';

/// سجل الأسعار الذاتي على الجهاز لأداة «قارن بين تاريخين».
///
/// ما يُسجَّل: لقطة حية «عالمي» فقط، طازجة (حتى 15 دقيقة)، بطابع مصدر غير مستقبلي
/// (ضمن [kMaxClockSkew])، لأصول بسعر جرام. لا تجريبي ولا قديم ولا مخترع ولا تعبئة رجعية.
/// اليوم = تاريخ UTC لوقت التقاط المصدر، وتبقى آخر لقطة طازجة في اليوم. السجل يبدأ
/// من أول تشغيل على هذا الجهاز؛ ما قبله «مفيش بيانات». هو في ملف مستقل عن قاعدة المحفظة
/// فلا يتأثر بالمالك ولا بالنسخ الاحتياطي ولا بالمزامنة.
class LocalPriceHistory implements PriceHistorySource {
  LocalPriceHistory._(this._db);

  final Database _db;

  static LocalPriceHistory openAt(String path) {
    final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
    db.execute('''
      CREATE TABLE IF NOT EXISTS price_snapshots (
        asset_code TEXT NOT NULL,
        day TEXT NOT NULL,
        price TEXT NOT NULL,
        stamp TEXT NOT NULL,
        captured_at TEXT NOT NULL,
        fx_as_of TEXT,
        PRIMARY KEY (asset_code, day)
      )''');
    return LocalPriceHistory._(db);
  }

  static String dayKey(DateTime d) {
    final u = d.toUtc();
    return '${u.year.toString().padLeft(4, '0')}-${u.month.toString().padLeft(2, '0')}-${u.day.toString().padLeft(2, '0')}';
  }

  /// يسجّل لقطات اللوحة المؤهلة ويرجع عددها. لا يرمي على لوحة غير مؤهلة، يتجاهلها.
  int record(PriceBoard board, {DateTime? now}) {
    final t = (now ?? mizanNow()).toUtc();
    if (board.stamp != SourceStamp.global) return 0;
    var n = 0;
    for (final q in board.quotes.values) {
      final price = q.rawEgpPerGram;
      if (price == null || price <= Decimal.zero) continue;
      if (q.stamp != SourceStamp.global || q.stale != StaleLevel.fresh) continue;
      final cap = q.capturedAt.toUtc();
      if (cap.isAfter(t.add(kMaxClockSkew))) continue;
      final day = dayKey(cap);
      // لا نستبدل لقطة أحدث بأقدم.
      _db.execute('''
        INSERT INTO price_snapshots (asset_code, day, price, stamp, captured_at, fx_as_of)
        VALUES (?, ?, ?, ?, ?, ?)
        ON CONFLICT(asset_code, day) DO UPDATE SET
          price = excluded.price, stamp = excluded.stamp,
          captured_at = excluded.captured_at, fx_as_of = excluded.fx_as_of
        WHERE excluded.captured_at > price_snapshots.captured_at''', [
        q.asset.code,
        day,
        price.toString(),
        q.stamp.name,
        cap.toIso8601String(),
        (q.fxAsOf ?? board.fxAsOf)?.toUtc().toIso8601String(),
      ]);
      n++;
    }
    return n;
  }

  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async {
    final r = _db.select(
      'SELECT * FROM price_snapshots WHERE asset_code = ? AND day = ?',
      [assetCode, dayKey(DateTime.utc(date.year, date.month, date.day))],
    );
    if (r.isEmpty) return null;
    final row = r.first;
    final price = Decimal.tryParse(row['price'] as String);
    final stamp = SourceStamp.values.where((s) => s.name == row['stamp']).firstOrNull;
    final cap = DateTime.tryParse(row['captured_at'] as String);
    if (price == null || stamp != SourceStamp.global || cap == null) return null;
    return DatedPrice(
      date: DateTime.utc(date.year, date.month, date.day),
      priceEgpPerGram: price,
      stamp: stamp!,
      capturedAt: cap,
      fxAsOf: DateTime.tryParse((row['fx_as_of'] as String?) ?? ''),
    );
  }

  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async {
    final r = _db.select(
      'SELECT MIN(day) AS a, MAX(day) AS b FROM price_snapshots WHERE asset_code = ?',
      [assetCode],
    );
    final a = r.first['a'] as String?;
    final b = r.first['b'] as String?;
    if (a == null || b == null) return null;
    return (DateTime.parse(a), DateTime.parse(b));
  }

  void close() => _db.close();
}

/// مسجّل اللقطات عند كل لوحة حية؛ null في الاختبارات والتشغيل بلا سجل.
final priceHistoryRecorderProvider = Provider<LocalPriceHistory?>((ref) => null);
