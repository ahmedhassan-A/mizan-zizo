import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/wallet/wallet_goals_sales.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Goals extends GoalsController {
  @override
  Future<List<Goal>> build() async =>
      [Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.fromInt(50), name: 'دهب الجواز')];
}

Bag _bag(String code, String w) => Bag(
    id: 'b-$code',
    assetCode: code,
    weightGrams: Decimal.parse(w),
    paidEgpPerGram: Decimal.fromInt(4000),
    boughtAt: DateTime(2026, 1, 1));

Future<void> _pump(WidgetTester t, List<Bag> bags) async {
  SharedPreferences.setMockInitialValues({});
  await t.pumpWidget(ProviderScope(
    overrides: [goalsProvider.overrideWith(_Goals.new)],
    child: MaterialApp(
      theme: MizanTheme.dark(),
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: GoalsSection(bags: bags))),
    ),
  ));
  await t.pump();
  await t.pump();
}

void main() {
  testWidgets('تقليل الحركة: شريط الهدف ثابت بلا LinearProgressIndicator المتحرك', (t) async {
    for (final reduce in [true, false]) {
      SharedPreferences.setMockInitialValues({});
      await t.pumpWidget(ProviderScope(
        overrides: [goalsProvider.overrideWith(_Goals.new)],
        child: MaterialApp(
          theme: MizanTheme.dark(),
          builder: (c, ch) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: reduce),
            child: ch!,
          ),
          home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(body: GoalsSection(bags: [_bag('GOLD_24', '10')]))),
        ),
      ));
      await t.pump();
      await t.pump();
      final card = find.byType(GoalsSection);
      expect(find.descendant(of: card, matching: find.byType(LinearProgressIndicator)),
          reduce ? findsNothing : findsWidgets,
          reason: 'reduce=$reduce');
      if (reduce) {
        // الشريط الثابت يعرض النسبة نفسها: 10جم من هدف 50جم = 0.2
        final box = t.widget<FractionallySizedBox>(find.descendant(
            of: card, matching: find.byType(FractionallySizedBox)));
        expect(box.widthFactor, closeTo(0.2, 1e-9));
      }
    }
  });


  testWidgets('no holdings of the metal: empty bar and an honest line, no invented progress', (t) async {
    await _pump(t, [_bag('SILVER_999', '10')]);
    expect(find.text('0%'), findsOneWidget);
    expect(find.textContaining('لسه مضفتش قطعة دهب'), findsOneWidget);
  });

  testWidgets('with gold holdings: progress and remaining; silver does not count', (t) async {
    await _pump(t, [_bag('GOLD_24', '10'), _bag('SILVER_999', '30')]);
    expect(find.text('20%'), findsOneWidget);
    expect(find.textContaining('فاضل 40'), findsOneWidget);
  });
}
