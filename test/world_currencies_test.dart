import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/l10n/strings_ext.dart';
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/core/assets/world_currencies.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/converter/converter_screen.dart';
import 'package:mizan/src/pricing/live_provider.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Decimal d(String s) => Decimal.parse(s);

String _row(String q, String rate, {String date = '2026-11-22'}) => '{"date":"$date","base":"USD","quote":"$q","rate":$rate}';

String _fx(List<String> extra) => '[${[
  _row('AED', '3.6725'),
  _row('EGP', '54.0'),
  _row('EUR', '0.9'),
  _row('GBP', '0.75'),
  _row('KWD', '0.31'),
  _row('SAR', '3.75'),
  ...extra,
].join(',')}]';

HttpGetText _fake(String fx) => (uri) async {
      if (uri.path == '/price/XAU') return '{"currency":"USD","name":"x","price":3539.0,"symbol":"XAU","updatedAt":"2026-11-22T20:32:40Z"}';
      if (uri.path == '/price/XAG') return '{"currency":"USD","name":"x","price":41.08,"symbol":"XAG","updatedAt":"2026-11-22T20:32:39Z"}';
      if (uri.host == 'api.frankfurter.dev') return fx;
      throw StateError('unexpected $uri');
    };

final _now = DateTime.utc(2026, 11, 22, 20, 33);

class _Spot implements SpotProvider {
  @override
  Future<SpotBundle> fetch() => LiveSpotProvider(
          get: _fake(_fx([_row('JPY', '160'), _row('IRR', '1961190'), _row('TRY', '42')])), now: () => _now)
      .fetch();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  group('catalog data', () {
    test('150+ currencies, unique codes, EGP and the six existing ones present, every one has Arabic + English + flag', () {
      expect(kWorldCurrencies.length, greaterThanOrEqualTo(150));
      expect(kWorldCurrencies.map((c) => c.code).toSet().length, kWorldCurrencies.length);
      for (final a in kAssets.where((a) => a.kind == AssetKind.currency)) {
        expect(kWorldCurrencyByCode.containsKey(a.code), isTrue, reason: a.code);
      }
      expect(kWorldCurrencyByCode.containsKey('EGP'), isTrue);
      for (final c in kWorldCurrencies) {
        expect(c.code, matches(RegExp(r'^[A-Z]{3}$')));
        expect(c.nameEn.trim(), isNotEmpty, reason: c.code);
        expect(RegExp(r'[\u0600-\u06FF]').hasMatch(c.nameAr), isTrue, reason: c.code);
        expect(c.flag.runes.length, 2, reason: c.code);
      }
      expect(kWorldCurrencyByCode['USD']!.flag, '\u{1F1FA}\u{1F1F8}');
      expect(kWorldCurrencyByCode['EGP']!.flag, '\u{1F1EA}\u{1F1EC}');
    });
    test('the six existing currencies keep the Arabic names from the catalog', () {
      for (final a in kAssets.where((a) => a.kind == AssetKind.currency)) {
        expect(kWorldCurrencyByCode[a.code]!.nameAr, a.nameAr, reason: a.code);
      }
    });
  });

  group('search', () {
    List<String> s(String q) => searchWorldCurrencies(q).map((c) => c.code).toList();
    test('by code, English name and Arabic name, case and diacritics insensitive', () {
      expect(s('jpy'), contains('JPY'));
      expect(s('yen'), contains('JPY'));
      expect(s('ين'), contains('JPY'));
      expect(s('دينار'), containsAll(['KWD', 'JOD', 'BHD']));
      expect(s('ريـال'), contains('SAR'));
      expect(s('استرليني'), contains('GBP')); // بلا همزة
      expect(s('دولار'), containsAll(['USD', 'CAD', 'AUD']));
    });
    test('empty query returns everything; nonsense returns nothing', () {
      expect(s('').length, kWorldCurrencies.length);
      expect(s('zzzzqq'), isEmpty);
    });
  });

  group('live provider with many currencies', () {
    test('extras are crossed through EGP; the six core rates are unchanged', () async {
      final b = await LiveSpotProvider(get: _fake(_fx([_row('JPY', '160'), _row('IRR', '1961190')])), now: () => _now).fetch();
      expect(b.usdEgp, d('54.0'));
      expect(b.fxToEgp['SAR']!.toDouble(), closeTo(54.0 / 3.75, 1e-9));
      expect(b.fxToEgp['JPY']!.toDouble(), closeTo(54.0 / 160, 1e-9));
      expect(b.fxToEgp['IRR']!.toDouble(), closeTo(54.0 / 1961190, 1e-12));
      expect(b.fxToEgp.keys.toSet(), containsAll({'EUR', 'SAR', 'GBP', 'AED', 'KWD', 'JPY', 'IRR'}));
    });
    test('a bad or stale extra drops only that currency, never the snapshot', () async {
      final fx = _fx([_row('JPY', '160'), _row('TRY', '-1'), _row('MXN', '0'), _row('BRL', '5.5', date: '2026-11-01'), _row('INR', '"x"')]);
      final b = await LiveSpotProvider(get: _fake(fx), now: () => _now).fetch();
      expect(b.fxToEgp.containsKey('JPY'), isTrue);
      for (final c in ['TRY', 'MXN', 'BRL', 'INR']) {
        expect(b.fxToEgp.containsKey(c), isFalse, reason: c);
      }
      expect(b.fxAsOf, DateTime.utc(2026, 11, 22)); // الأساسية فقط تحدد fxAsOf
    });
    test('a missing core currency still fails the whole snapshot (strict core)', () async {
      final fx = _fx([_row('JPY', '160')]).replaceAll(_row('KWD', '0.31'), '');
      expect(() => LiveSpotProvider(get: _fake(fx.replaceAll(',,', ',')), now: () => _now).fetch(), throwsA(isA<SpotUnavailable>()));
    });
    test('request asks for every world currency in one call', () async {
      Uri? seen;
      await LiveSpotProvider(
        get: (u) async {
          if (u.host == 'api.frankfurter.dev') seen = u;
          return _fake(_fx([]))(u);
        },
        now: () => _now,
      ).fetch();
      final q = seen!.queryParameters['quotes']!.split(',');
      expect(q.length, greaterThanOrEqualTo(150));
      expect(q, containsAll(['EGP', 'JPY', 'TRY', 'KWD']));
      expect(q.contains('USD'), isFalse);
    });
    test('cache round trip keeps the extras', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final b = await LiveSpotProvider(get: _fake(_fx([_row('JPY', '160')])), now: () => _now).fetch();
      await PrefsSpotCache().save(b);
      final back = await PrefsSpotCache().load();
      expect(back!.fxToEgp['JPY'], b.fxToEgp['JPY']);
    });
  });

  group('converter screen', () {
    setUp(() async {
      final l = services.FontLoader('IBMPlexSansArabic')..addFont(File('assets/fonts/IBMPlexSansArabic-Regular.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
      await l.load();
      final i = services.FontLoader('MaterialIcons')..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
      await i.load();
    });

    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [spotProviderProvider.overrideWithValue(_Spot())],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('en'),
          localizationsDelegates: [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: AppStrings.supportedLocales,
          home: const ConverterScreen(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('open picker, search "yen", pick JPY, convert USD to JPY through EGP', (tester) async {
      UiLang.english = true;
      addTearDown(() => UiLang.english = false);
      await pump(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/converter_after_closed.png'));
      await tester.tap(find.byKey(const Key('converter-to')));
      await tester.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/converter_after_open.png'));
      await tester.enterText(find.byKey(const Key('currency-search')), 'yen');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('currency-JPY')), findsOneWidget);
      expect(find.byKey(const Key('currency-EUR')), findsNothing);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/converter_after_search.png'));
      await tester.tap(find.byKey(const Key('currency-JPY')));
      await tester.pumpAndSettle();
      // 100 USD -> EGP 5400 -> JPY: 5400 / (54/160) = 16000
      expect(tester.widget<Text>(find.byKey(const Key('converter-result'))).data, '16,000.00 JPY');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Arabic search finds a currency; an unknown query shows the empty state', (tester) async {
      UiLang.english = true;
      addTearDown(() => UiLang.english = false);
      await pump(tester);
      await tester.tap(find.byKey(const Key('converter-from')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('currency-search')), 'ليرة');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('currency-TRY')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('currency-search')), 'qqqq');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('currency-empty')), findsOneWidget);
    });

    testWidgets('a currency with no live rate is listed as unavailable and converts to "unavailable", never a guess', (tester) async {
      UiLang.english = true;
      addTearDown(() => UiLang.english = false);
      await pump(tester);
      await tester.tap(find.byKey(const Key('converter-to')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('currency-search')), 'baht');
      await tester.pumpAndSettle();
      expect(find.text('Rate unavailable right now'), findsOneWidget);
      await tester.tap(find.byKey(const Key('currency-THB')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('converter-unavailable')), findsOneWidget);
    });
  });
}
