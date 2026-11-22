import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/money/money.dart';
import 'models.dart';
import 'provider.dart';

/// فشل جلب أسعار حية صالحة. لا تُركَّب أرقام بديلة: المستدعي يعرض الحالة بصدق.
class SpotUnavailable implements Exception {
  const SpotUnavailable(this.reason);
  final String reason;
  @override
  String toString() => 'SpotUnavailable: $reason';
}

typedef HttpGetText = Future<String> Function(Uri uri);

/// جلب HTTP بسيط بمهلة؛ أي حالة غير 200 تُرفض.
Future<String> defaultHttpGetText(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
    // مصدر المعادن يرد 429 على وكيل المستخدم الافتراضي لـ Dart: نعرّف التطبيق باسمه.
    req.headers.set(HttpHeaders.userAgentHeader, 'Mizan/1.0 (Flutter; gold and silver price tracker)');
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw SpotUnavailable('HTTP ${res.statusCode} من ${uri.host}');
    }
    return await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 10));
  } on SpotUnavailable {
    rethrow;
  } catch (e) {
    throw SpotUnavailable('تعذر الاتصال بـ ${uri.host}');
  } finally {
    client.close(force: true);
  }
}

Decimal _positive(Object? v, String what) {
  if (v is! num || !v.isFinite) throw SpotUnavailable('قيمة غير صالحة: $what');
  final d = parsePositiveDecimal(v.toString());
  if (d == null || d <= zero) throw SpotUnavailable('قيمة غير صالحة: $what');
  return d;
}

/// مزود الأسعار العالمية الحية (docs/PRICE-SOURCES.md):
/// المعادن من gold-api.com (دولار للأوقية التروي)، والدولار والعملات من Frankfurter
/// (أسعار مرجعية يومية). الناتج موسوم global (مشتق عالمي × دولار)، لا سوق محلي.
class LiveSpotProvider implements SpotProvider {
  LiveSpotProvider({HttpGetText? get, DateTime Function()? now})
      : _get = get ?? defaultHttpGetText,
        _now = now ?? DateTime.now;

  final HttpGetText _get;
  final DateTime Function() _now;

  static const _metalsHost = 'api.gold-api.com';
  static const _fxQuotes = ['EGP', 'EUR', 'SAR', 'GBP', 'AED', 'KWD'];

  /// أقدم عمر مقبول لطابع المعدن قبل رفض اللقطة كلها (الأقدم من هذا لا يُسمى حيًّا).
  static const maxMetalAge = Duration(hours: 6);

  Future<(Decimal, DateTime)> _metal(String symbol) async {
    final body = await _get(Uri.https(_metalsHost, '/price/$symbol'));
    final Object? j;
    try {
      j = jsonDecode(body);
    } catch (_) {
      throw SpotUnavailable('رد غير مفهوم لسعر $symbol');
    }
    if (j is! Map || j['symbol'] != symbol || j['currency'] != 'USD') {
      throw SpotUnavailable('رد غير متطابق لسعر $symbol');
    }
    final price = _positive(j['price'], symbol);
    final ts = DateTime.tryParse('${j['updatedAt']}');
    if (ts == null || !ts.isUtc && !'${j['updatedAt']}'.endsWith('Z')) {
      throw SpotUnavailable('طابع زمني غير صالح لـ $symbol');
    }
    return (price, ts.toUtc());
  }

  /// المصدر يطلب عدم الاستعلام أسرع من مرة كل 30 ثانية: نعيد آخر رد ناجح داخل هذه المدة.
  static const minInterval = Duration(seconds: 30);
  SpotBundle? _last;
  DateTime? _lastFetchedAt;
  Future<SpotBundle>? _inflight;

  @override
  Future<SpotBundle> fetch() {
    final last = _last;
    final at = _lastFetchedAt;
    if (last != null && at != null && _now().difference(at) < minInterval) return Future.value(last);
    return _inflight ??= _fetchFresh().then((b) {
      _last = b;
      _lastFetchedAt = _now();
      return b;
    }).whenComplete(() => _inflight = null);
  }

  Future<SpotBundle> _fetchFresh() async {
    final results = await Future.wait<Object>([
      _metal('XAU'),
      _metal('XAG'),
      _get(Uri.https('api.frankfurter.dev', '/v2/rates', {'base': 'USD', 'quotes': _fxQuotes.join(',')})),
    ]);
    final (xau, xauTs) = results[0] as (Decimal, DateTime);
    final (xag, xagTs) = results[1] as (Decimal, DateTime);

    final Object? fx;
    try {
      fx = jsonDecode(results[2] as String);
    } catch (_) {
      throw const SpotUnavailable('رد غير مفهوم لأسعار العملات');
    }
    if (fx is! List) throw const SpotUnavailable('رد غير متطابق لأسعار العملات');
    final perUsd = <String, Decimal>{};
    for (final e in fx) {
      if (e is Map && e['base'] == 'USD' && e['quote'] is String && _fxQuotes.contains(e['quote'])) {
        perUsd[e['quote'] as String] = _positive(e['rate'], 'USD/${e['quote']}');
      }
    }
    for (final q in _fxQuotes) {
      if (!perUsd.containsKey(q)) throw SpotUnavailable('ينقص سعر العملة $q');
    }
    final usdEgp = perUsd['EGP']!;
    // العملة مقابل الجنيه = (جنيه لكل دولار) ÷ (عملة لكل دولار).
    final fxToEgp = <String, Decimal>{
      for (final q in _fxQuotes.where((q) => q != 'EGP'))
        q: (usdEgp / perUsd[q]!).toDecimal(scaleOnInfinitePrecision: 28),
    };

    final now = _now().toUtc();
    var captured = xauTs.isBefore(xagTs) ? xauTs : xagTs;
    if (captured.isAfter(now)) captured = now; // ساعة الخادم أسبق من ساعة الجهاز: لا طابع من المستقبل.
    if (now.difference(captured) > maxMetalAge) {
      throw const SpotUnavailable('أسعار المعادن قديمة جدًّا لتُعرض حية');
    }
    return SpotBundle(
      xauUsd: xau,
      xagUsd: xag,
      usdEgp: usdEgp,
      fxToEgp: fxToEgp,
      capturedAt: captured,
      stamp: SourceStamp.global,
    );
  }
}

/// تخزين آخر لقطة حية صالحة على الجهاز.
abstract class SpotCache {
  Future<SpotBundle?> load();
  Future<void> save(SpotBundle b);
}

class PrefsSpotCache implements SpotCache {
  static const _k = 'prices.lastSpot.v1';

  @override
  Future<SpotBundle?> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_k);
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, Object?>;
      if (m['stamp'] != 'global') return null;
      return SpotBundle(
        xauUsd: Decimal.parse(m['xau'] as String),
        xagUsd: Decimal.parse(m['xag'] as String),
        usdEgp: Decimal.parse(m['usdEgp'] as String),
        fxToEgp: {for (final e in (m['fx'] as Map).entries) e.key as String: Decimal.parse(e.value as String)},
        capturedAt: DateTime.parse(m['at'] as String).toUtc(),
        stamp: SourceStamp.global,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(SpotBundle b) async {
    if (b.stamp != SourceStamp.global) return;
    final p = await SharedPreferences.getInstance();
    await p.setString(
        _k,
        jsonEncode({
          'xau': b.xauUsd.toString(),
          'xag': b.xagUsd.toString(),
          'usdEgp': b.usdEgp.toString(),
          'fx': {for (final e in b.fxToEgp.entries) e.key: e.value.toString()},
          'at': b.capturedAt.toIso8601String(),
          'stamp': 'global',
        }));
  }
}

/// الحي أولًا؛ عند الفشل آخر لقطة حية محفوظة بوقتها الحقيقي (فتظهر قديمة بصدق
/// بحسب 9.9)، وإن لم توجد فالخطأ يصل للواجهة. لا أرقام تجريبية في الطريق.
class LiveWithCacheProvider implements SpotProvider {
  LiveWithCacheProvider({required this.live, required this.cache});
  final SpotProvider live;
  final SpotCache cache;

  @override
  Future<SpotBundle> fetch() async {
    try {
      final b = await live.fetch();
      unawaited(cache.save(b).catchError((_) {}));
      return b;
    } catch (_) {
      final cached = await cache.load();
      if (cached != null) return cached;
      rethrow;
    }
  }
}
