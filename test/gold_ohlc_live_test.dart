// LIVE end-to-end read of the dev Supabase gold_ohlc_daily through the real client + real card.
// Skipped unless --dart-define=MIZAN_LIVE_SUPABASE_URL=... and MIZAN_LIVE_ANON_KEY=... are supplied at run time.
// The public anon key is never committed. Writes a real-fonts PNG of the card to MIZAN_LIVE_PNG (default /tmp/ohlc_live_card.png).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' as services;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/gold_ohlc.dart';
import 'package:mizan/src/features/prices/gold_ohlc_card.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'support/flutter_paths.dart';

const _url = String.fromEnvironment('MIZAN_LIVE_SUPABASE_URL');
const _key = String.fromEnvironment('MIZAN_LIVE_ANON_KEY');
const _png = String.fromEnvironment('MIZAN_LIVE_PNG', defaultValue: '/tmp/ohlc_live_card.png');

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
    'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  final live = _url.isNotEmpty && _key.isNotEmpty;
  setUp(() async => _fonts());
  testWidgets('live anon read through SupabaseGoldOhlcSource + real card pixels', (t) async {
    final rows = (await t.runAsync(() => HttpOverrides.runWithHttpOverrides(
        () => SupabaseGoldOhlcSource(SupabaseClient(_url, _key)).recent(30).timeout(const Duration(seconds: 20)), _RealNet())))!;
    expect(rows, isNotEmpty, reason: 'anon must be able to read at least the first stored day');
    for (final r in rows) {
      expect(r.high >= r.low, isTrue);
    }
    // ignore: avoid_print
    print('live rows: ${rows.length}, newest day ${rows.first.day.toIso8601String().substring(0, 10)}');

    final key = GlobalKey();
    t.view.physicalSize = const Size(780, 900);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [goldOhlcSourceProvider.overrideWithValue(_Fixed(rows))],
      child: RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('ar'),
          home: Directionality(
              textDirection: TextDirection.rtl,
              child: const Scaffold(body: SingleChildScrollView(child: GoldOhlcCard()))),
        ),
      ),
    ));
    await t.pumpAndSettle();
    if (rows.length == 1) expect(find.textContaining('يوم واحد مسجل فقط'), findsOneWidget);
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final bytes = await t.runAsync(() async {
      final img = await boundary.toImage(pixelRatio: 1.0);
      return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    });
    File(_png).writeAsBytesSync(bytes!);
  }, skip: !live);
}

class _Fixed implements GoldOhlcSource {
  _Fixed(this.rows);
  final List<GoldOhlcDay> rows;
  @override
  Future<List<GoldOhlcDay>> recent(int days) async => rows;
}

// Opt-in live test only: bypass the test binding's mocked HttpClient (which returns 400).
class _RealNet extends HttpOverrides {}
