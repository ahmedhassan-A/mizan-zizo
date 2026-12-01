import '../core/assets/world_currencies.dart';
import 'package:mizan/src/core/clock.dart';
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
  const SpotUnavailable(this.reason, {this.retryAfter});
  final String reason;

  /// عند تقييد المصدر (429/503): أقل مدة انتظار قبل أي طلب جديد لهذا المصدر.
  final Duration? retryAfter;
  @override
  String toString() => 'SpotUnavailable: $reason';
}

typedef HttpGetText = Future<String> Function(Uri uri);

/// سقف حجم رد مصدر الأسعار (رد JSON الطبيعي أصغر بكثير). أي رد أكبر يُرفض ولا يُحمَّل كاملاً في الذاكرة.
const int kMaxPriceResponseBytes = 512 * 1024;

/// يقرأ الجسم كنص مع سقف بايتات؛ يقطع القراءة فوراً عند تجاوزه (لا يعتمد على Content-Length).
Future<String> readCappedText(Stream<List<int>> body, int maxBytes) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in body) {
    bytes.add(chunk);
    if (bytes.length > maxBytes) {
      throw const SpotUnavailable('response too large');
    }
  }
  return utf8.decode(bytes.takeBytes());
}

/// جلب HTTP بسيط بمهلة؛ أي حالة غير 200 تُرفض.
Future<String> defaultHttpGetText(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
    // وكيل مستخدم وصفي صادق للتطبيق. (في فحص يدوي رفض المصدر وكيل Dart الافتراضي بـ 429 وقبل
    // غيره؛ لا توثيق للمصدر يطلب ذلك. لا نتحايل: عند أي 429 نتوقف وفق Retry-After.)
    req.headers.set(HttpHeaders.userAgentHeader, 'Mizan/1.0 (Flutter; gold and silver price tracker)');
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final res = await req.close().timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) {
      // لا نستنزف الجسم (قد لا ينتهي): client.close(force: true) في finally يقطع الاتصال.
      Duration? wait;
      if (res.statusCode == 429 || res.statusCode == 503) {
        final ra = res.headers.value(HttpHeaders.retryAfterHeader);
        final secs = int.tryParse(ra ?? '');
        // Retry-After بالثواني (نتجاهل صيغة التاريخ)؛ وإلا نوقف المصدر دقيقتين على الأقل.
        wait = Duration(seconds: (secs != null && secs > 0) ? secs : 120);
        if (wait < const Duration(seconds: 120)) wait = const Duration(seconds: 120);
      }
      throw SpotUnavailable('HTTP ${res.statusCode} from ${uri.host}', retryAfter: wait);
    }
    if (res.contentLength > kMaxPriceResponseBytes) {
      throw SpotUnavailable('response too large from ${uri.host}');
    }
    return await readCappedText(res, kMaxPriceResponseBytes).timeout(const Duration(seconds: 10));
  } on SpotUnavailable {
    rethrow;
  } catch (e) {
    throw SpotUnavailable('connection failed: ${uri.host}');
  } finally {
    client.close(force: true);
  }
}

Decimal _positive(Object? v, String what) {
  if (v is! num || !v.isFinite) throw SpotUnavailable('invalid value: $what');
  final d = parsePositiveDecimal(v.toString());
  if (d == null || d <= zero) throw SpotUnavailable('invalid value: $what');
  return d;
}

/// حدود معقولة واسعة جدًا تكشف رد المصدر المعطوب (صفر تقريبًا أو أضعاف مضاعفة)، ولا تمثل سعرًا ولا توقعًا للسوق:
/// قيمة خارجها تُرفض فتبقى آخر لقطة سليمة بدل عرض رقم خاطئ كأنه حي.
const kXauUsdPlausible = (min: 300, max: 50000);
const kXagUsdPlausible = (min: 3, max: 2000);
const kFxPerUsdPlausible = (min: 0.001, max: 5000);

void _inRange(Decimal d, ({num min, num max}) r, String what) {
  final v = d.toDouble();
  if (v < r.min || v > r.max) throw SpotUnavailable('implausible value: $what');
}

/// مزود الأسعار العالمية الحية (docs/PRICE-SOURCES.md):
/// المعادن من gold-api.com (دولار للأوقية التروي)، والدولار والعملات من Frankfurter
/// (أسعار مرجعية يومية). الناتج موسوم global (مشتق عالمي × دولار)، لا سوق محلي.
class LiveSpotProvider implements SpotProvider {
  LiveSpotProvider({HttpGetText? get, DateTime Function()? now})
      : _get = get ?? defaultHttpGetText,
        _now = now ?? mizanNow;

  final HttpGetText _get;
  final DateTime Function() _now;

  static const _metalsHost = 'api.gold-api.com';
  static const _fxQuotes = ['EGP', 'EUR', 'SAR', 'GBP', 'AED', 'KWD'];

  /// عملات المحوّل الإضافية (بقية عملات العالم): تُطلب مع الأساسية في نفس الطلب، وتُقبل بتساهل:
  /// سعر غير صالح أو قديم أو خارج المدى يُسقط تلك العملة وحدها، ولا يُفشل اللقطة كلها.
  static final _extraQuotes = [
    for (final c in kWorldCurrencies)
      if (c.code != 'USD' && !_fxQuotes.contains(c.code)) c.code,
  ];
  static const _extraPerUsdPlausible = (min: 0.0001, max: 10000000);

  /// أقدم عمر مقبول لطابع المعدن قبل رفض اللقطة كلها (الأقدم من هذا لا يُسمى حيًّا).
  static const maxMetalAge = Duration(hours: 6);

  /// حتى هذا الوقت لا نرسل أي طلب لهذا المضيف (بعد 429/503).
  final Map<String, DateTime> _blockedUntil = {};

  Future<String> _guarded(Uri uri) async {
    final until = _blockedUntil[uri.host];
    if (until != null && _now().isBefore(until)) {
      throw SpotUnavailable('source ${uri.host} asked to slow down; no requests until cooldown ends');
    }
    try {
      return await _get(uri);
    } on SpotUnavailable catch (e) {
      if (e.retryAfter != null) _blockedUntil[uri.host] = _now().add(e.retryAfter!);
      rethrow;
    }
  }

  Future<(Decimal, DateTime)> _metal(String symbol) async {
    final body = await _guarded(Uri.https(_metalsHost, '/price/$symbol'));
    final Object? j;
    try {
      j = jsonDecode(body);
    } catch (_) {
      throw SpotUnavailable('unrecognized response for $symbol');
    }
    if (j is! Map || j['symbol'] != symbol || j['currency'] != 'USD') {
      throw SpotUnavailable('mismatched response for $symbol');
    }
    final price = _positive(j['price'], symbol);
    _inRange(price, symbol == 'XAU' ? kXauUsdPlausible : kXagUsdPlausible, symbol);
    final ts = DateTime.tryParse('${j['updatedAt']}');
    if (ts == null || !ts.isUtc && !'${j['updatedAt']}'.endsWith('Z')) {
      throw SpotUnavailable('invalid timestamp for $symbol');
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
      _guarded(Uri.https('api.frankfurter.dev', '/v2/rates', {'base': 'USD', 'quotes': [..._fxQuotes, ..._extraQuotes].join(',')})),
    ]);
    final (xau, xauTs) = results[0] as (Decimal, DateTime);
    final (xag, xagTs) = results[1] as (Decimal, DateTime);

    final Object? fx;
    try {
      fx = jsonDecode(results[2] as String);
    } catch (_) {
      throw const SpotUnavailable('unrecognized FX response');
    }
    if (fx is! List) throw const SpotUnavailable('mismatched FX response');
    final perUsd = <String, Decimal>{};
    final extraPerUsd = <String, Decimal>{};
    DateTime? fxAsOf;
    final nowFx = _now().toUtc();
    for (final e in fx) {
      if (e is! Map || e['base'] != 'USD' || e['quote'] is! String) continue;
      final q = e['quote'] as String;
      if (_fxQuotes.contains(q)) {
        perUsd[q] = _positive(e['rate'], 'USD/$q');
        _inRange(perUsd[q]!, kFxPerUsdPlausible, 'USD/$q');
        final d = DateTime.tryParse('${e['date']}');
        if (d == null) throw SpotUnavailable('invalid date for $q');
        final du = DateTime.utc(d.year, d.month, d.day);
        if (fxAsOf == null || du.isBefore(fxAsOf)) fxAsOf = du;
      } else if (_extraQuotes.contains(q)) {
        try {
          final r = _positive(e['rate'], 'USD/$q');
          _inRange(r, _extraPerUsdPlausible, 'USD/$q');
          final d = DateTime.tryParse('${e['date']}');
          if (d == null) continue;
          if (nowFx.difference(DateTime.utc(d.year, d.month, d.day)) > const Duration(days: 5)) continue;
          extraPerUsd[q] = r;
        } on SpotUnavailable {
          continue; // عملة إضافية واحدة سيئة لا تُسقط الباقي.
        }
      }
    }
    for (final q in _fxQuotes) {
      if (!perUsd.containsKey(q)) throw SpotUnavailable('missing FX quote $q');
    }
    final usdEgp = perUsd['EGP']!;
    // العملة مقابل الجنيه = (جنيه لكل دولار) ÷ (عملة لكل دولار).
    final fxToEgp = <String, Decimal>{
      for (final q in _fxQuotes.where((q) => q != 'EGP'))
        q: (usdEgp / perUsd[q]!).toDecimal(scaleOnInfinitePrecision: 28),
      for (final e in extraPerUsd.entries) e.key: (usdEgp / e.value).toDecimal(scaleOnInfinitePrecision: 28),
    };

    final now = _now().toUtc();
    // أسعار العملات مرجعية يومية: نرفض ما هو أقدم من 5 أيام (عطلة نهاية الأسبوع والأعياد تُغطّى).
    if (fxAsOf == null || now.difference(fxAsOf) > const Duration(days: 5)) {
      throw const SpotUnavailable('FX quotes too old');
    }
    var captured = xauTs.isBefore(xagTs) ? xauTs : xagTs;
    if (captured.isAfter(now)) captured = now; // ساعة الخادم أسبق من ساعة الجهاز: لا طابع من المستقبل.
    if (now.difference(captured) > maxMetalAge) {
      throw const SpotUnavailable('metal quotes too old to show live');
    }
    return SpotBundle(
      xauUsd: xau,
      xagUsd: xag,
      usdEgp: usdEgp,
      fxToEgp: fxToEgp,
      capturedAt: captured,
      stamp: SourceStamp.global,
      fxAsOf: fxAsOf,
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
        fxAsOf: m['fxAsOf'] == null ? null : DateTime.tryParse(m['fxAsOf'] as String)?.toUtc(),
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
          if (b.fxAsOf != null) 'fxAsOf': b.fxAsOf!.toIso8601String(),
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
