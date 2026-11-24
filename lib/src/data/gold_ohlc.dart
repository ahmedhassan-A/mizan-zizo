import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// شمعة يومية عالمية للذهب: دولار لكل أونصة تروي، يوم UTC كامل (مصدر gold-api.com عبر مخزن Supabase).
/// ليست سعر محلات مصر ولا بالجنيه: لا تحويل لعملة ولا إسقاط على عيار هنا.
class GoldOhlcDay {
  const GoldOhlcDay({
    required this.day,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
  });

  final DateTime day; // UTC date at 00:00
  final Decimal open;
  final Decimal high;
  final Decimal low;
  final Decimal close;

  bool get isUp => close >= open;
}

/// يحوّل صفوف الجدول إلى شموع. صف غير سليم (قيمة غير موجبة، أو high/low لا تحوي open/close، أو تاريخ
/// معطوب) يُسقَط ولا يُصحَّح ولا يُفسَّر. المخرجات مرتبة تصاعديًا بلا يوم مكرر.
List<GoldOhlcDay> parseGoldOhlcRows(List<dynamic> rows) {
  final byDay = <DateTime, GoldOhlcDay>{};
  for (final r in rows) {
    if (r is! Map) continue;
    try {
      final d = DateTime.parse(r['day'] as String);
      final day = DateTime.utc(d.year, d.month, d.day);
      final o = Decimal.parse('${r['open']}');
      final h = Decimal.parse('${r['high']}');
      final l = Decimal.parse('${r['low']}');
      final c = Decimal.parse('${r['close']}');
      final ok = [o, h, l, c].every((v) => v > Decimal.zero) &&
          h >= o && h >= c && h >= l && l <= o && l <= c;
      if (!ok) continue;
      byDay[day] = GoldOhlcDay(day: day, open: o, high: h, low: l, close: c);
    } catch (_) {
      continue;
    }
  }
  final out = byDay.values.toList()..sort((a, b) => a.day.compareTo(b.day));
  return out;
}

abstract class GoldOhlcSource {
  /// آخر [days] يومًا مسجلًا (قد يكون أقل: التاريخ يبدأ من أول تشغيل للمهمة اليومية).
  Future<List<GoldOhlcDay>> recent(int days);
}

class SupabaseGoldOhlcSource implements GoldOhlcSource {
  SupabaseGoldOhlcSource(this._client);
  final SupabaseClient _client;

  @override
  Future<List<GoldOhlcDay>> recent(int days) async {
    final rows = await _client
        .from('gold_ohlc_daily')
        .select('day,open,high,low,close')
        .order('day', ascending: false)
        .limit(days);
    return parseGoldOhlcRows(rows);
  }
}

/// null = غير متاح في البناء (بلا Supabase): الكارت لا يظهر ولا يُفبرك شيء.
final goldOhlcSourceProvider = Provider<GoldOhlcSource?>((ref) => null);

final goldOhlcProvider = FutureProvider<List<GoldOhlcDay>>((ref) async {
  final s = ref.watch(goldOhlcSourceProvider);
  if (s == null) return const [];
  return s.recent(30);
});
