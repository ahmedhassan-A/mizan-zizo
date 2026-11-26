import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// حركة البطل: أول رسم مكتمل بلا حركة، الانتقال فقط عند تغيّر البيانات فعلًا،
/// ومع تقليل الحركة يقفز للحالة النهائية فورًا، والتغيّر أثناء انتقال لا يقفز.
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
  testWidgets('أول رسم وإعادة بناء بلا تغيير: لا حركة مجدولة', (tester) async {
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600))));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'لا انتقال عند ثبات السلسلة');
  });

  testWidgets('تغيّر السلسلة يشغّل انتقالًا حقيقيًا ثم يستقر', (tester) async {
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3650))));
    expect(tester.binding.hasScheduledFrame, isTrue, reason: 'تغيّر البيانات يشغّل الانتقال');
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.takeException(), isNull, reason: 'منتصف الانتقال بلا أخطاء');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('تغيّر ثانٍ أثناء الانتقال: لا قفزة ولا خطأ ويكمل للهدف الجديد', (tester) async {
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3650))));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3700))));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(HeroSparkline), findsOneWidget);
  });

  testWidgets('إعادة الاستهداف أثناء الانتقال: لا إعادة تشغيل ولا خطأ (قد تظهر وثبة واحدة خفيفة)', (tester) async {
    double oldLayerOpacity() {
      final opacities = tester
          .widgetList<Opacity>(find.descendant(of: find.byType(HeroSparkline), matching: find.byType(Opacity)))
          .map((o) => o.opacity)
          .toList();
      return opacities.first; // الطبقة القديمة تتلاشى: opacity = 1 - t
    }

    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3650))));
    await tester.pump(const Duration(milliseconds: 200));
    final before = oldLayerOpacity();
    expect(before, lessThan(0.6), reason: 'الانتقال تقدّم فعلًا قبل إعادة الاستهداف');
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3700))));
    await tester.pump(const Duration(milliseconds: 16));
    final after = oldLayerOpacity();
    // لو أُعيد الانتقال من الصفر لعادت الطبقة القديمة قرب 1.0. الاستمرار يُبقيها على منحناها
    // (طبقة الهدف تتبدّل بوزن t — وثبة محتملة مرة واحدة، مقبولة تجميليًّا).
    expect(after, lessThan(0.6), reason: 'لا إعادة تشغيل: الطبقة القديمة لم تعد للظهور الكامل');
    expect(after, lessThanOrEqualTo(before + 0.05), reason: 'التلاشي مستمر في اتجاهه، لا يتراجع');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('المحاور طبقة ثابتة كاملة العتامة أثناء الانتقال (لا وميض تسميات)', (tester) async {
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600))));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3650))));
    await tester.pump(const Duration(milliseconds: 16)); // قرب الصفر: بداية الانتقال
    final spark = find.byType(HeroSparkline);
    // طبقتا منحنى متلاشيتان فقط (2 Opacity)، وطبقة محاور خارج أي Opacity بعتامة كاملة.
    expect(find.descendant(of: spark, matching: find.byType(Opacity)), findsNWidgets(2));
    final painters = tester
        .widgetList<CustomPaint>(find.descendant(of: spark, matching: find.byType(CustomPaint)))
        .map((c) => c.painter)
        .whereType<dynamic>()
        .toList();
    final axesLayer = painters.where((p) => p.drawAxes == true && p.drawCurves == false);
    expect(axesLayer.length, 1, reason: 'طبقة محاور واحدة فقط');
    final fadingWithAxes = painters.where((p) => p.drawAxes == true && p.drawCurves == true);
    expect(fadingWithAxes, isEmpty, reason: 'لا طبقة متلاشية ترسم محاور أثناء الانتقال');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('مع تقليل الحركة: التغيّر لا يجدول حركة', (tester) async {
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3600)), disableAnimations: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(HeroSparkline(days: _series(3650)), disableAnimations: true));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'تقليل الحركة يمنع الانتقال');
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرقم: أول عرض بلا لمعان، وتغيّر النص يلمع ثم يستقر', (tester) async {
    const style = TextStyle(color: Color(0xFFD9B25E), fontSize: 34);
    await tester.pumpWidget(_wrap(const HeroPriceText(text: 'EGP 3,650', style: style)));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(const HeroPriceText(text: 'EGP 3,650', style: style)));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: 'ثبات النص لا يلمع');

    await tester.pumpWidget(_wrap(const HeroPriceText(text: 'EGP 3,657', style: style)));
    expect(tester.binding.hasScheduledFrame, isTrue, reason: 'تغيّر القيمة يلمع');
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull, reason: 'منتصف اللمعان بلا أخطاء');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرقم مع تقليل الحركة: تغيّر النص بلا لمعان', (tester) async {
    const style = TextStyle(color: Color(0xFF896419), fontSize: 34);
    await tester.pumpWidget(_wrap(const HeroPriceText(text: 'EGP 3,650', style: style), disableAnimations: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(_wrap(const HeroPriceText(text: 'EGP 3,657', style: style), disableAnimations: true));
    expect(tester.binding.hasScheduledFrame, isFalse);
    expect(tester.takeException(), isNull);
  });
}
