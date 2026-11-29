import 'dart:io';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/pricing/live_provider.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

Decimal d(String s) => Decimal.parse(s);

const _fx =
    '[{"date":"2026-11-22","base":"USD","quote":"AED","rate":3.6725},{"date":"2026-11-22","base":"USD","quote":"EGP","rate":53.856},'
    '{"date":"2026-11-23","base":"USD","quote":"EUR","rate":0.91024},{"date":"2026-11-23","base":"USD","quote":"GBP","rate":0.76189},'
    '{"date":"2026-11-22","base":"USD","quote":"KWD","rate":0.31027},{"date":"2026-11-22","base":"USD","quote":"SAR","rate":3.75}]';

String metal(String sym, String price, {String cur = 'USD', String at = '2026-11-22T20:32:40Z'}) =>
    '{"currency":"$cur","name":"x","price":$price,"symbol":"$sym","updatedAt":"$at"}';

HttpGetText fake({String? xau, String? xag, String? fx}) => (uri) async {
      if (uri.path == '/price/XAU') return xau ?? metal('XAU', '3539.0');
      if (uri.path == '/price/XAG') return xag ?? metal('XAG', '41.080002', at: '2026-11-22T20:32:39Z');
      if (uri.host == 'api.frankfurter.dev') {
        expect(uri.queryParameters['base'], 'USD');
        return fx ?? _fx;
      }
      throw StateError('unexpected $uri');
    };

final _now = DateTime.utc(2026, 11, 22, 20, 33);

void main() {
  test('جلب صالح: أرقام من الرد حرفيًّا، ختم عالمي، وقت الأقدم، تقاطع العملات من الدولار', () async {
    final b = await LiveSpotProvider(get: fake(), now: () => _now).fetch();
    expect(b.stamp, SourceStamp.global);
    expect(b.xauUsd, d('3539.0'));
    expect(b.xagUsd, d('41.080002'));
    expect(b.usdEgp, d('53.856'));
    expect(b.capturedAt, DateTime.utc(2026, 11, 22, 20, 32, 39));
    // SAR = 53.856 / 3.75
    expect(b.fxToEgp['SAR']!.toDouble(), closeTo(14.3616, 1e-9));
    expect(b.fxToEgp['EUR']!.toDouble(), closeTo(53.856 / 0.91024, 1e-6));
    expect(b.fxToEgp.keys.toSet(), {'EUR', 'SAR', 'GBP', 'AED', 'KWD'});
    // العملات مرجعية يومية: يُسجَّل تاريخ أقدم سعر ولا يُنسب للحظة المعدن.
    expect(b.fxAsOf, DateTime.utc(2026, 11, 22));
  });

  test('عملات أقدم من 5 أيام تُرفض ولا تُوسم حية', () async {
    final old = _fx.replaceAll('2026-11-22', '2026-11-10').replaceAll('2026-11-23', '2026-11-10');
    expect(() => LiveSpotProvider(get: fake(fx: old), now: () => _now).fetch(), throwsA(isA<SpotUnavailable>()));
  });

  test('429: يتوقف المصدر طوال مهلة الانتظار دون طلبات جديدة ثم يعود', () async {
    var calls = 0;
    var clock = _now;
    final inner = fake();
    final p = LiveSpotProvider(
      get: (uri) async {
        calls++;
        if (uri.host == 'api.gold-api.com' && calls <= 2) {
          throw const SpotUnavailable('HTTP 429', retryAfter: Duration(seconds: 120));
        }
        return inner(uri);
      },
      now: () => clock,
    );
    await expectLater(p.fetch(), throwsA(isA<SpotUnavailable>()));
    final after = calls;
    clock = clock.add(const Duration(seconds: 60));
    await expectLater(p.fetch(), throwsA(isA<SpotUnavailable>()));
    // المضيف الموقوف لم يستقبل طلبات جديدة خلال المهلة.
    expect(calls - after <= 1, true); // فقط طلب العملات (مضيف آخر)
    clock = clock.add(const Duration(seconds: 120));
    final b = await p.fetch();
    expect(b.stamp, SourceStamp.global);
  });

  test('رفض: رمز مخالف، عملة غير دولار، سعر صفر/سالب/نص، طابع ناقص، عملة ناقصة، JSON تالف', () async {
    Future<void> bad(HttpGetText g) async => expect(
        () => LiveSpotProvider(get: g, now: () => _now).fetch(), throwsA(isA<SpotUnavailable>()));
    await bad(fake(xau: metal('XAG', '3539.0')));
    await bad(fake(xau: metal('XAU', '3539.0', cur: 'EUR')));
    await bad(fake(xau: metal('XAU', '0')));
    await bad(fake(xau: metal('XAU', '-5')));
    await bad(fake(xau: metal('XAU', '"3539"')));
    await bad(fake(xau: metal('XAU', '3539.0', at: 'not-a-date')));
    await bad(fake(fx: _fx.replaceAll('"quote":"SAR"', '"quote":"XXX"')));
    await bad(fake(fx: _fx.replaceAll('"rate":53.856', '"rate":0')));
    await bad(fake(xag: '{oops'));
    await bad(fake(fx: '{}'));
  });

  test('أسعار معدن قديمة أكثر من 6 ساعات تُرفض بدل أن تُعرض حية، وطابع المستقبل لا يتجاوز الآن', () async {
    expect(() => LiveSpotProvider(get: fake(), now: () => _now.add(const Duration(hours: 7))).fetch(),
        throwsA(isA<SpotUnavailable>()));
    final future = fake(xau: metal('XAU', '3539', at: '2026-11-22T20:50:00Z'), xag: metal('XAG', '41', at: '2026-11-22T20:51:00Z'));
    final b = await LiveSpotProvider(get: future, now: () => _now).fetch();
    expect(b.capturedAt, _now);
  });

  test('لا استعلام أسرع من 30 ثانية: رد مخزن داخل المدة، وجلب جديد بعدها، وطلبان متزامنان يشتركان', () async {
    var calls = 0;
    var t = _now;
    final inner = fake();
    final p = LiveSpotProvider(get: (u) { calls++; return inner(u); }, now: () => t);
    await Future.wait([p.fetch(), p.fetch()]);
    expect(calls, 3); // XAU + XAG + FX مرة واحدة لا مرتين
    await p.fetch();
    expect(calls, 3);
    t = t.add(const Duration(seconds: 31));
    await p.fetch();
    expect(calls, 6);
  });

  test('فشل الشبكة بلا لقطة محفوظة: يصل الخطأ ولا رقم تجريبي', () async {
    SharedPreferences.setMockInitialValues({});
    final p = LiveWithCacheProvider(
        live: LiveSpotProvider(get: (u) async => throw const SpotUnavailable('x'), now: () => _now),
        cache: PrefsSpotCache());
    expect(p.fetch(), throwsA(isA<SpotUnavailable>()));
  });

  test('لقطة حية ناجحة تُحفظ؛ عند الفشل لاحقًا تُعاد بوقتها الأصلي (تظهر قديمة بصدق)', () async {
    SharedPreferences.setMockInitialValues({});
    final cache = PrefsSpotCache();
    final ok = LiveWithCacheProvider(live: LiveSpotProvider(get: fake(), now: () => _now), cache: cache);
    final first = await ok.fetch();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final failing = LiveWithCacheProvider(
        live: LiveSpotProvider(get: (u) async => throw const SpotUnavailable('x'), now: () => _now), cache: cache);
    final second = await failing.fetch();
    expect(second.capturedAt, first.capturedAt);
    expect(second.xauUsd, first.xauUsd);
    expect(second.fxToEgp['EUR'], first.fxToEgp['EUR']);
    expect(second.stamp, SourceStamp.global);
  });

  test('الكاش لا يحفظ لقطة تجريبية ولا يقرأ ختمًا غير عالمي', () async {
    SharedPreferences.setMockInitialValues({'prices.lastSpot.v1': '{"stamp":"demo","xau":"1"}'});
    expect(await PrefsSpotCache().load(), isNull);
  });

  test('readCappedText: body at the cap passes, over the cap is rejected without reading on', () async {
    final ok = await readCappedText(Stream.fromIterable([List.filled(1000, 65)]), 1000);
    expect(ok.length, 1000);
    var pulled = 0;
    Stream<List<int>> endless() async* {
      while (true) {
        pulled++;
        yield List.filled(1024, 65);
      }
    }

    await expectLater(readCappedText(endless(), 4096), throwsA(isA<SpotUnavailable>()));
    expect(pulled, lessThan(10));
  });

  var stopServers = false;
  Future<HttpServer> endlessServer({required int status, int? declared}) async {
    stopServers = false;
    addTearDown(() => stopServers = true);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      req.response.statusCode = status;
      if (declared != null) req.response.contentLength = declared;
      final chunk = List.filled(16 * 1024, 65);
      try {
        while (!stopServers) {
          req.response.add(chunk);
          await req.response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
      } catch (_) {}
    });
    return server;
  }

  test('huge declared Content-Length: rejected promptly, no unbounded drain', () async {
    final server = await endlessServer(status: 200, declared: 1 << 30);
    addTearDown(() => server.close(force: true));
    final sw = Stopwatch()..start();
    await expectLater(defaultHttpGetText(Uri.parse('http://127.0.0.1:${server.port}/')), throwsA(isA<SpotUnavailable>()));
    expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('never-ending 200 without length: cut at the cap', () async {
    final server = await endlessServer(status: 200);
    addTearDown(() => server.close(force: true));
    final sw = Stopwatch()..start();
    await expectLater(defaultHttpGetText(Uri.parse('http://127.0.0.1:${server.port}/')), throwsA(isA<SpotUnavailable>()));
    expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('never-ending non-200 response: rejected promptly, no drain', () async {
    final server = await endlessServer(status: 500);
    addTearDown(() => server.close(force: true));
    final sw = Stopwatch()..start();
    await expectLater(defaultHttpGetText(Uri.parse('http://127.0.0.1:${server.port}/')), throwsA(isA<SpotUnavailable>()));
    expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
  });

  group('implausible upstream values are rejected, not shown as live', () {
    for (final c in [
      ('gold near zero', () => fake(xau: metal('XAU', '0.5'))),
      ('gold 100x', () => fake(xau: metal('XAU', '354000.0'))),
      ('silver near zero', () => fake(xag: metal('XAG', '0.01', at: '2026-11-22T20:32:39Z'))),
      ('usd/egp absurd', () => fake(fx: _fx.replaceAll('53.856', '53856000'))),
    ]) {
      test(c.$1, () {
        expect(() => LiveSpotProvider(get: c.$2(), now: () => _now).fetch(), throwsA(isA<SpotUnavailable>()));
      });
    }
    test('current-market values still pass', () async {
      final b = await LiveSpotProvider(get: fake(xau: metal('XAU', '3668.5')), now: () => _now).fetch();
      expect(b.xauUsd, d('3668.5'));
    });
  });
}
