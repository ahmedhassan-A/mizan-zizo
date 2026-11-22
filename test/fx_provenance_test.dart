import 'flutter_test_config.dart' show kTestNow;
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:mizan/src/pricing/derive.dart';

void main() {
  testWidgets('الشارة تعرض تاريخ الصرف المرجعي منفصلًا للسوق العالمي فقط', (t) async {
    Widget host(SourceStamp s, DateTime? fx) => MaterialApp(
          theme: MizanTheme.dark(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: Center(child: StampBadge(stamp: s, fxAsOf: fx, capturedAt: kTestNow))),
          ),
        );
    await t.pumpWidget(host(SourceStamp.global, DateTime.utc(2026, 11, 20)));
    expect(find.textContaining('سعر الصرف مرجعي يومي بتاريخ 2026/11/20'), findsOneWidget);
    await t.pumpWidget(host(SourceStamp.global, null));
    expect(find.textContaining('سعر الصرف مرجعي'), findsNothing);
    await t.pumpWidget(host(SourceStamp.demo, DateTime.utc(2026, 11, 20)));
    expect(find.textContaining('سعر الصرف مرجعي'), findsNothing);
  });

  test('تاريخ الصرف يصل من اللقطة إلى اللوحة وكل سعر', () {
    final spot = SpotBundle(
      xauUsd: Decimal.parse('3500'),
      xagUsd: Decimal.parse('40'),
      usdEgp: Decimal.parse('50'),
      fxToEgp: {for (final c in ['EUR', 'SAR', 'GBP', 'AED', 'KWD']) c: Decimal.parse('10')},
      capturedAt: DateTime.utc(2026, 11, 22, 20),
      stamp: SourceStamp.global,
      fxAsOf: DateTime.utc(2026, 11, 20),
    );
    final board = PriceDeriver(PricingConfig.defaults).derive(spot);
    expect(board.fxAsOf, DateTime.utc(2026, 11, 20));
    expect(board.quotes.values.every((q) => q.fxAsOf == DateTime.utc(2026, 11, 20)), true);
  });
}
