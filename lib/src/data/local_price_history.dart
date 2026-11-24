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
/// اليوم = اليوم التقويمي المحلي للجهاز وقت التقاط المصدر (تاريخ يختاره المستخدم في المنتقي
/// يطابق نفس اليوم؛ مصر بتوقيتها الصيفي والشتوي يحسبه نظام الجهاز). يُخزَّن معه لحظة المصدر
/// الأصلية (UTC) وإزاحة التوقيت المستخدمة والعملة والوحدة صراحةً. تبقى آخر لقطة طازجة في اليوم. السجل يبدأ
/// من أول تشغيل على هذا الجهاز؛ ما قبله «مفيش بيانات». هو في ملف مستقل عن قاعدة المحفظة
/// فلا يتأثر بالمالك ولا بالنسخ الاحتياطي ولا بالمزامنة.
class LocalPriceHistory implements PriceHistorySource {
  LocalPriceHistory._(this._db, this._offsetFor);

  final Database _db;
  final Duration Function(DateTime utc) _offsetFor;

  /// [offsetFor]: إزاحة التوقيت المحلي عند لحظة معينة؛ الافتراضي توقيت الجهاز الفعلي.
  static LocalPriceHistory openAt(String path, {Duration Function(DateTime utc)? offsetFor}) {
    final db = path == ':memory:' ? sqlite3.openInMemory() : sqlite3.open(path);
    db.execute('''
      CREATE TABLE IF NOT EXISTS price_snapshots (
        asset_code TEXT NOT NULL,
        day TEXT NOT NULL,
        price TEXT NOT NULL,
        currency TEXT NOT NULL,
        unit TEXT NOT NULL,
        utc_offset_min INTEGER NOT NULL,
        stamp TEXT NOT NULL,
        captured_at TEXT NOT NULL,
        fx_as_of TEXT,
        PRIMARY KEY (asset_code, day)
      )''');
    return LocalPriceHistory._(db, offsetFor ?? (u) => u.toLocal().timeZoneOffset);
  }

  /// اليوم المحلي لتاريخ مثبَّت على الحائط (سنة/شهر/يوم) كما اختاره المستخدم.
  static String dayKey(DateTime d) {
    final u = DateTime.utc(d.year, d.month, d.day);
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
      final offset = _offsetFor(cap);
      final day = dayKey(cap.add(offset));
      // لا نستبدل لقطة أحدث بأقدم.
      _db.execute('''
        INSERT INTO price_snapshots (asset_code, day, price, currency, unit, utc_offset_min, stamp, captured_at, fx_as_of)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON CONFLICT(asset_code, day) DO UPDATE SET
          price = excluded.price, stamp = excluded.stamp,
          captured_at = excluded.captured_at, fx_as_of = excluded.fx_as_of
        WHERE excluded.captured_at > price_snapshots.captured_at''', [
        q.asset.code,
        day,
        price.toString(),
        'EGP',
        'gram',
        offset.inMinutes,
        q.stamp.name,
        cap.toIso8601String(),
        (q.fxAsOf ?? board.fxAsOf)?.toUtc().toIso8601String(),
      ]);
      n++;
    }
    return n;
  }

  /// إغلاق أمس لكل أصل (آخر لقطة طازجة عالمية سُجّلت في اليوم المحلي السابق مباشرةً).
  /// لا إغلاق = غياب الأصل من الخريطة: التغير «—» ولا إطلاق لتنبيه نسبة التغير (9.8).
  /// يوم أقدم من أمس لا يُستخدم بديلًا: ليس «إغلاق أمس».
  Map<String, Decimal> previousCloseMap({DateTime? now}) {
    final t = (now ?? mizanNow());
    final local = t.toUtc().add(_offsetFor(t.toUtc()));
    final y = DateTime.utc(local.year, local.month, local.day).subtract(const Duration(days: 1));
    final out = <String, Decimal>{};
    for (final r in _db.select('SELECT * FROM price_snapshots WHERE day = ?', [dayKey(y)])) {
      if (r['currency'] != 'EGP' || r['unit'] != 'gram' || r['stamp'] != SourceStamp.global.name) continue;
      final price = Decimal.tryParse(r['price'] as String);
      if (price == null || price <= Decimal.zero) continue;
      out[r['asset_code'] as String] = price;
    }
    return out;
  }

  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async {
    final r = _db.select(
      'SELECT * FROM price_snapshots WHERE asset_code = ? AND day = ?',
      [assetCode, dayKey(date)],
    );
    if (r.isEmpty) return null;
    final row = r.first;
    final price = Decimal.tryParse(row['price'] as String);
    final stamp = SourceStamp.values.where((s) => s.name == row['stamp']).firstOrNull;
    final cap = DateTime.tryParse(row['captured_at'] as String);
    // الوحدة والعملة صريحتان: أي صف غير جنيه/جرام يُرفض بدل أن يُفسَّر.
    if (row['currency'] != 'EGP' || row['unit'] != 'gram') return null;
    if (price == null || stamp != SourceStamp.global || cap == null) return null;
    return DatedPrice(
      date: DateTime(date.year, date.month, date.day),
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
    DateTime ymd(String x) {
      final d = DateTime.parse(x);
      return DateTime(d.year, d.month, d.day);
    }

    return (ymd(a), ymd(b));
  }

  @override
  Future<List<DatedPrice>> series(String assetCode) async {
    final rows = _db.select('SELECT day FROM price_snapshots WHERE asset_code = ? ORDER BY day ASC', [assetCode]);
    final out = <DatedPrice>[];
    for (final r in rows) {
      final d = DateTime.parse(r['day'] as String);
      // نفس التحقق الصارم في priceOn: صف غير سليم يُسقَط ولا يُفسَّر.
      final p = await priceOn(assetCode, DateTime(d.year, d.month, d.day));
      if (p != null) out.add(p);
    }
    return out;
  }

  /// للاختبارات فقط: الصفوف الخام.
  List<Map<String, Object?>> debugRows() => _db.select('SELECT * FROM price_snapshots').map((r) => Map<String, Object?>.from(r)).toList();

  void close() => _db.close();
}

/// مسجّل اللقطات عند كل لوحة حية؛ null في الاختبارات والتشغيل بلا سجل.
final priceHistoryRecorderProvider = Provider<LocalPriceHistory?>((ref) => null);
