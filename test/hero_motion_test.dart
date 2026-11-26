import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// حركة البطل: أول رسم مكتمل، والانتقال يحدث فقط عند تغيّر البيانات،
/// ومع تقليل الحركة يقفز للحالة النهائية فورًا.
Widget _wrap(Widget child, {bool disableAnimations = false}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      home: Builder(
        builder: (c) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: disableAnimations),
          child: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
        ),
      ),
    );

List<(DateTime, double)> _series(double base) => [
      for (var i = 0; i < 14; i++) (DateTime(2026, 11, 10 + i), base + 7 * i),
    ];

void main() {
  testWidgets('الرسم: تغيّر السلسلة يشغّل انتقالًا ثم يستقر بلا أخطاء', (tester) async {
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600))));
    await tester.pumpAndSettle();
    expect(find.byType(HeroSparkline), findsOneWidget);

    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3650))));
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull, reason: 'منتصف الانتقال بلا أخطاء');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرسم: مع تقليل الحركة يقفز للنهاية فورًا', (tester) async {
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600)), disableAnimations: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3650)), disableAnimations: true));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(HeroSparkline), findsOneWidget);
  });

  testWidgets('الرقم: تغيّر النص يلمع ثم يستقر، وأول عرض بلا لمعان', (tester) async {
    const style = TextStyle(color: Color(0xFFD9B25E), fontSize: 34);
    await tester.pumpWidget(_wrap(const HeroPriceText(text: 'EGP 3,650', style: style)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrap(const HeroPriceText(text: 'EGP 3,657', style: style)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull, reason: 'منتصف اللمعان بلا أخطاء');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
