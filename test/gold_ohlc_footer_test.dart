import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/gold_ohlc.dart';
import 'package:mizan/src/features/prices/gold_ohlc_card.dart';

class _Src implements GoldOhlcSource {
  _Src(this.n);
  final int n;
  @override
  Future<List<GoldOhlcDay>> recent(int days) async => [
        for (var i = 0; i < n; i++)
          GoldOhlcDay(
              day: DateTime.utc(2026, 11, 23 - i),
              open: Decimal.parse('3585'),
              high: Decimal.parse('3690.05'),
              low: Decimal.parse('3569.2'),
              close: Decimal.parse('3626.8999')),
      ];
}

Future<void> _pump(WidgetTester t, int n) async {
  await t.pumpWidget(ProviderScope(
    overrides: [goldOhlcSourceProvider.overrideWithValue(_Src(n))],
    child: const MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: SingleChildScrollView(child: GoldOhlcCard())))),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('one live row: footer says one recorded day, never a 30-day history', (t) async {
    await _pump(t, 1);
    expect(find.textContaining('يوم واحد مسجل فقط'), findsOneWidget);
    expect(find.textContaining('30'), findsNothing);
  });
  testWidgets('several rows: footer shows the real count', (t) async {
    await _pump(t, 5);
    expect(find.textContaining('5 يوم مسجل'), findsOneWidget);
  });
}
