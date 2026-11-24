import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:decimal/decimal.dart';
import 'package:mizan/src/data/gold_ohlc.dart';
import 'package:mizan/src/features/prices/gold_ohlc_card.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}




class _Src implements GoldOhlcSource {
  @override
  Future<List<GoldOhlcDay>> recent(int days) async => _rows;
}

GoldOhlcDay G(int i, String o, String h, String l, String c) => GoldOhlcDay(
    day: DateTime.utc(2026, 10, 25).add(Duration(days: i)),
    open: Decimal.parse(o), high: Decimal.parse(h), low: Decimal.parse(l), close: Decimal.parse(c));

final _rows = <GoldOhlcDay>[
  G(0, '3400.00', '3418.61', '3356.69', '3370.94'),
  G(1, '3370.94', '3410.09', '3364.30', '3389.45'),
  G(2, '3389.45', '3415.38', '3319.67', '3331.16'),
  G(3, '3331.16', '3361.05', '3284.86', '3301.62'),
  G(4, '3301.62', '3367.27', '3280.64', '3350.36'),
  G(5, '3350.36', '3371.23', '3283.24', '3309.94'),
  G(6, '3309.94', '3341.48', '3288.15', '3317.95'),
  G(7, '3317.95', '3341.91', '3246.50', '3266.28'),
  G(8, '3266.28', '3272.05', '3218.80', '3245.44'),
  G(9, '3245.44', '3269.87', '3218.47', '3246.90'),
  G(10, '3246.90', '3307.76', '3232.03', '3279.74'),
  G(11, '3279.74', '3339.97', '3251.35', '3323.85'),
  G(12, '3323.85', '3385.54', '3315.46', '3378.11'),
  G(13, '3378.11', '3407.24', '3330.41', '3346.32'),
  G(14, '3346.32', '3380.31', '3328.63', '3367.78'),
  G(15, '3367.78', '3381.55', '3338.32', '3357.94'),
  G(16, '3357.94', '3401.50', '3335.89', '3373.90'),
  G(17, '3373.90', '3461.07', '3344.12', '3434.66'),
  G(18, '3434.66', '3471.00', '3408.14', '3461.92'),
  G(19, '3461.92', '3554.94', '3442.70', '3527.33'),
  G(20, '3527.33', '3570.40', '3501.54', '3560.12'),
  G(21, '3560.12', '3586.81', '3553.54', '3574.68'),
  G(22, '3574.68', '3655.44', '3567.47', '3625.69'),
  G(23, '3625.69', '3685.03', '3616.92', '3669.77'),
  G(24, '3669.77', '3693.99', '3621.16', '3647.98'),
  G(25, '3647.98', '3668.34', '3587.60', '3593.72'),
  G(26, '3593.72', '3640.39', '3566.70', '3627.12'),
  G(27, '3627.12', '3712.24', '3597.16', '3694.60'),
  G(28, '3694.60', '3701.53', '3654.87', '3674.86'),
  G(29, '3674.86', '3684.79', '3603.74', '3618.94'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());
  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    testWidgets('ohlc card $tag (synthetic data)', (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        overrides: [goldOhlcSourceProvider.overrideWithValue(_Src())],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('ar'),
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(s)), child: w!),
          home: Directionality(textDirection: TextDirection.rtl, child: const Scaffold(body: SingleChildScrollView(child: GoldOhlcCard()))),
        ),
      ));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/gold_ohlc_card_$tag.png'));
    });
  }
}
