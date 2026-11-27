import 'dart:convert';

import 'package:decimal/decimal.dart';

import 'derive.dart';

/// إعدادات التسعير عن بُعد (صف واحد للقراءة فقط من جدول app_config).
/// التطبيق لا يكتب أبدًا. أي حقل ناقص أو سالب أو خارج الحدود يرجع لقيمته الافتراضية،
/// فلا يكسر خطأ في الصف أسعار المستخدم، ولا يقدر الصف يضع رقمًا شاذًا.
class PricingConfigParser {
  const PricingConfigParser._();

  static Decimal? _num(Object? v, {required Decimal min, required Decimal max}) {
    if (v == null) return null;
    final d = Decimal.tryParse(v.toString());
    if (d == null || d < min || d > max) return null;
    return d;
  }

  /// [json]: خريطة الحقول: fx_premium_pct 0..15، gold_spread_egp 0..200،
  /// pound_factor 0.9..1.1، pound_spread_egp 0..1000، buy_premium_pct 0..15.
  static PricingConfig fromJson(Map<String, dynamic> json) {
    final d = PricingConfig.dealerEstimate;
    return PricingConfig(
      fxPremiumPct: _num(json['fx_premium_pct'], min: Decimal.zero, max: Decimal.fromInt(15)) ?? d.fxPremiumPct,
      goldSpreadEgpPerGram: _num(json['gold_spread_egp'], min: Decimal.zero, max: Decimal.fromInt(200)) ?? d.goldSpreadEgpPerGram,
      poundFactor: _num(json['pound_factor'], min: Decimal.parse('0.9'), max: Decimal.parse('1.1')) ?? d.poundFactor,
      poundSpreadEgp: _num(json['pound_spread_egp'], min: Decimal.zero, max: Decimal.fromInt(1000)) ?? d.poundSpreadEgp,
      buyPremiumPct: _num(json['buy_premium_pct'], min: Decimal.zero, max: Decimal.fromInt(15)) ?? d.buyPremiumPct,
    );
  }

  static PricingConfig? fromJsonString(String? s) {
    if (s == null) return null;
    try {
      final m = jsonDecode(s);
      return m is Map<String, dynamic> ? fromJson(m) : null;
    } catch (_) {
      return null;
    }
  }
}

/// مصدر الإعداد عن بُعد: يُرجع خريطة الصف أو null. التنفيذ الحقيقي يقرأ بمفتاح anon فقط.
abstract class PricingConfigSource {
  Future<Map<String, dynamic>?> fetch();
}
