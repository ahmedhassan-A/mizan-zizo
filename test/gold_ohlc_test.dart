import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/gold_ohlc.dart';
import 'package:mizan/src/features/prices/gold_ohlc_card.dart';
import 'package:mizan/src/theme/app_theme.dart';

class _Src implements GoldOhlcSource {
  _Src(this.rows);
  final List<GoldOhlcDay> rows;
  @override
  Future<List<GoldOhlcDay>> recent(int days) async => rows;
}

GoldOhlcDay d(int day, String o, String h, String l, String c) => GoldOhlcDay(
    day: DateTime.utc(2026, 11, day),
    open: Decimal.parse(o),
    high: Decimal.parse(h),
    low: Decimal.parse(l),
    close: Decimal.parse(c));

void main() {
  test('الصفوف: الصالح يُقبل مرتبًا، والمعطوب يُسقَط بلا تصحيح، والمكرر ليوم واحد', () {
    final out = parseGoldOhlcRows([
      {'day': '2026-11-23', 'open': 3585.0, 'high': 3690.05, 'low': 3569.2, 'close': 3626.9},
      {'day': '2026-11-22', 'open': '3500', 'high': '3600', 'low': '3490', 'close': '3585'},
      {'day': '2026-11-21', 'open': 3500, 'high': 3400, 'low': 3300, 'close': 3350}, // high < open
      {'day': '2026-11-20', 'open': 0, 'high': 1, 'low': 0, 'close': 1}, // غير موجب
      {'day': 'x', 'open': 1, 'high': 1, 'low': 1, 'close': 1},
      'junk',
      {'day': '2026-11-23', 'open': 3586, 'high': 3690, 'low': 3569, 'close': 3627},
    ]);
    expect(out.map((e) => e.day.day), [22, 23]);
    expect(out.last.open, Decimal.parse('3586'), reason: 'اليوم المكرر: آخر صف');
  });

  testWidgets('الكارت: يخفي نفسه بلا بيانات، ويعرض الشمعة الأخيرة بتسمية دولار/أونصة صريحة', (t) async {
    Widget host(GoldOhlcSource? s) => ProviderScope(
          overrides: [goldOhlcSourceProvider.overrideWithValue(s)],
          child: MaterialApp(theme: MizanTheme.dark(), home: const Scaffold(body: GoldOhlcCard())),
        );
    await t.pumpWidget(host(null));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('gold-ohlc-card')), findsNothing);

    await t.pumpWidget(host(_Src([d(22, '3500', '3600', '3490', '3585'), d(23, '3585', '3690.05', '3569.2', '3626.9')])));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('gold-ohlc-card')), findsOneWidget);
    expect(find.textContaining('دولار لكل أونصة'), findsOneWidget);
    expect(find.textContaining('مش سعر المحلات'), findsOneWidget);
    expect(find.textContaining('3,690.05'), findsOneWidget);
    expect(find.textContaining('2026-11-23'), findsOneWidget);
  });
}
