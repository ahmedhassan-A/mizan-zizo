import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// مرجع الصرف في نقاط المقارنة التاريخية: يظهر للسوق العالمي فقط، ولا يُخترع لغيره.
void main() {
  Future<void> pump(WidgetTester t, DatedPrice d) => t.pumpWidget(MaterialApp(
        theme: MizanTheme.dark(),
        home: Scaffold(body: StampBadge(stamp: d.stamp, capturedAt: d.capturedAt, fxAsOf: d.fxAsOf)),
      ));

  DatedPrice point(SourceStamp s, {DateTime? fx}) => DatedPrice(
        date: DateTime.utc(2026, 11, 1),
        priceEgpPerGram: Decimal.parse('3000.5'),
        stamp: s,
        capturedAt: DateTime.utc(2026, 11, 1, 12),
        fxAsOf: fx,
      );

  testWidgets('نقطة عالمية بمرجع صرف: التاريخ ظاهر', (t) async {
    await pump(t, point(SourceStamp.global, fx: DateTime.utc(2026, 10, 30)));
    expect(find.textContaining('2026/10/30'), findsOneWidget);
  });

  testWidgets('نقطة عالمية بلا مرجع صرف: لا سطر صرف مخترع', (t) async {
    await pump(t, point(SourceStamp.global));
    expect(find.textContaining('سعر الصرف'), findsNothing);
  });

  testWidgets('نقطة تجريبية: موسومة تجريبية ولا يظهر مرجع صرف حتى لو وُجد', (t) async {
    await pump(t, point(SourceStamp.demo, fx: DateTime.utc(2026, 10, 30)));
    expect(find.text('بيانات تجريبية'), findsOneWidget);
    expect(find.textContaining('سعر الصرف'), findsNothing);
  });
}
