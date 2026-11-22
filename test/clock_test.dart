import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'flutter_test_config.dart' show kTestNow;

void main() {
  final saved = mizanClock;
  tearDown(() => mizanClock = saved);

  Widget badge(DateTime captured) => MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: Center(child: StampBadge(stamp: SourceStamp.global, capturedAt: captured))),
        ),
      );

  group('stalenessText', () {
    test('حدود الدقائق والساعات والأيام', () {
      expect(stalenessText(Duration.zero), 'الآن');
      expect(stalenessText(const Duration(minutes: 2)), 'منذ دقيقتين');
      expect(stalenessText(const Duration(minutes: 5)), 'منذ 5 دقائق');
      expect(stalenessText(const Duration(minutes: 11)), 'منذ 11 دقيقة');
      expect(stalenessText(const Duration(hours: 3)), 'منذ 3 ساعات');
      expect(stalenessText(const Duration(hours: 12)), 'منذ 12 ساعة');
      expect(stalenessText(const Duration(hours: 24)), 'منذ يوم');
      expect(stalenessText(const Duration(hours: 49)), 'منذ يومين');
      expect(stalenessText(const Duration(days: 5)), 'منذ 5 أيام');
      expect(stalenessText(const Duration(days: 40)), 'منذ 40 يومًا');
    });

    test('زمن مستقبلي (انحراف ساعة) لا يظهر سالبًا', () {
      expect(stalenessText(const Duration(hours: -3)), 'الآن');
    });
  });

  group('الشارة تتبع ساعة العرض لا ساعة الحفظ', () {
    testWidgets('تقدّم الساعة يغيّر النص والطابع المحفوظ ثابت', (t) async {
      final captured = kTestNow.subtract(const Duration(minutes: 10));
      await t.pumpWidget(badge(captured));
      expect(find.text('منذ 10 دقائق'), findsOneWidget);
      mizanClock = () => kTestNow.add(const Duration(hours: 2));
      await t.pumpWidget(badge(captured.add(const Duration(microseconds: 1)))); // إعادة بناء
      expect(find.text('منذ ساعتين'), findsOneWidget);
    });

    testWidgets('عبور منتصف الليل', (t) async {
      final captured = DateTime.utc(2026, 11, 22, 21, 59);
      mizanClock = () => DateTime.utc(2026, 11, 22, 22, 1);
      await t.pumpWidget(badge(captured));
      expect(find.text('منذ دقيقتين'), findsOneWidget);
      mizanClock = () => DateTime.utc(2026, 11, 23, 0, 1); // بعد منتصف الليل
      await t.pumpWidget(badge(captured.add(const Duration(microseconds: 1))));
      expect(find.text('منذ ساعتين'), findsOneWidget);
    });

    testWidgets('فتح تقرير قديم لا يبدو طازجًا', (t) async {
      final old = kTestNow.subtract(const Duration(days: 40));
      await t.pumpWidget(badge(old));
      expect(find.text('الآن'), findsNothing);
      expect(find.text('منذ 40 يومًا'), findsOneWidget);
    });

    testWidgets('طابع مستقبلي يُعرض «الآن» لا قيمة سالبة', (t) async {
      await t.pumpWidget(badge(kTestNow.add(const Duration(hours: 5))));
      expect(find.text('الآن'), findsOneWidget);
    });
  });
}
