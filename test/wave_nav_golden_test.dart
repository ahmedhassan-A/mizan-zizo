import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' as services;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/flutter_paths.dart';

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
    ..addFont(
      File(materialIconsPath())
          .readAsBytes()
          .then((b) => b.buffer.asByteData()),
    );
  await icons.load();
}

/// إطارات حركة الشريط: مستقر، منتصف الانتقال، مستقر على الهدف، وبلا حركة (تقليل الحركة).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async => _fonts());

  Widget host(int index, {bool reduce = false, int unread = 0, double width = 390, double scale = 1}) =>
      MediaQuery(
    data: MediaQueryData(size: Size(width, 100), disableAnimations: reduce, textScaler: TextScaler.linear(scale)),
    child: MaterialApp(
      theme: MizanTheme.dark(),
      debugShowCheckedModeBanner: false,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFF0A0C0F),
          body: Align(
            alignment: Alignment.bottomCenter,
            child: RepaintBoundary(
              key: const ValueKey('nav'),
              child: WaveNav(
                currentIndex: index,
                onTap: (_) {},
                unreadAlerts: unread,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> shot(WidgetTester t, String name) => expectLater(
    find.byKey(const ValueKey('nav')),
    matchesGoldenFile('goldens/wave_nav_$name.png'),
  );

  testWidgets('wave nav motion frames', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 100));
    await t.pumpWidget(host(0));
    await t.pumpAndSettle();
    await shot(t, '0_home');
    await t.pumpWidget(host(3, unread: 2));
    await t.pump(const Duration(milliseconds: 90));
    await shot(t, '1_moving');
    await t.pump(const Duration(milliseconds: 90));
    await shot(t, '2_moving_late');
    await t.pumpAndSettle();
    await shot(t, '3_alerts');
    // الهدف النهائي مطابق لمركز التبويب الرابع من اليمين.
    final tab = t.getCenter(find.text('التنبيهات'));
    expect(tab.dx, lessThan(390 / 2)); // RTL: الرابع يسار المنتصف
    await t.pumpWidget(host(1, reduce: true));
    await t.pump(); // بلا حركة: يصل فورًا
    await shot(t, '4_reduced_motion_prices');
    await t.binding.setSurfaceSize(null);
  });

  // إطارات كثيفة لانتقال حقيقي (كل 20ms) تُكتب فقط عند ضبط WAVE_NAV_FRAMES=المسار، لفحص الحركة بصريًّا.
  testWidgets('wave nav dense transition frames', (t) async {
    final out = Platform.environment['WAVE_NAV_FRAMES'];
    if (out == null) return;
    await t.binding.setSurfaceSize(const Size(390, 100));
    await t.pumpWidget(host(0, unread: 2));
    await t.pumpAndSettle();
    await t.pumpWidget(host(4, unread: 2));
    Directory(out).createSync(recursive: true);
    for (var i = 0; i < 16; i++) {
      final boundary = t.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('nav')),
      );
      await t.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        File('$out/f${i.toString().padLeft(2, '0')}.png')
            .writeAsBytesSync(bytes!.buffer.asUint8List());
      });
      await t.pump(const Duration(milliseconds: 20));
    }
    await t.binding.setSurfaceSize(null);
  });

  // عرض القوس ينتقل تدريجيًّا مع التسمية الجديدة (لا يقفز)، وبتقليل الحركة يصل فورًا.
  testWidgets('wave nav arch width animates between tabs', (t) async {
    double halfOf() {
      final cp = t.widgetList<CustomPaint>(find.descendant(
        of: find.byType(WaveNav),
        matching: find.byType(CustomPaint),
      )).firstWhere((w) => w.painter.runtimeType.toString() == '_BumpPainter');
      return (cp.painter! as dynamic).half as double;
    }

    await t.binding.setSurfaceSize(const Size(320, 100));
    await t.pumpWidget(host(0, width: 320, scale: 2));
    await t.pumpAndSettle();
    final from = halfOf();
    await t.pumpWidget(host(3, width: 320, scale: 2));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    final mid = halfOf();
    await t.pumpAndSettle();
    final to = halfOf();
    expect((to - from).abs(), greaterThan(1), reason: 'يلزم اختلاف عرض القوس بين التبويبين');
    expect(mid, isNot(from));
    expect(mid, isNot(to), reason: 'منتصف الانتقال بين العرضين');
    await t.pumpWidget(host(0, width: 320, scale: 2, reduce: true));
    await t.pump();
    expect(halfOf(), closeTo(from, 0.01), reason: 'بلا حركة: يصل فورًا');
    await t.binding.setSurfaceSize(null);
  });

  // عرض ضيق (320) وخط كبير (1.5x و2x): لا overflow ولا قص، والتبويبات الخمسة كلها ظاهرة.
  for (final c in [(320.0, 1.0), (320.0, 2.0), (360.0, 1.5)]) {
    testWidgets('wave nav narrow ${c.$1} scale ${c.$2}', (t) async {
      final sem = t.ensureSemantics();
      await t.binding.setSurfaceSize(Size(c.$1, 100));
      for (var i = 0; i < 5; i++) {
        await t.pumpWidget(host(i, unread: 12, width: c.$1, scale: c.$2));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'overflow at tab $i');
        final bar = t.getRect(find.byKey(const ValueKey('nav')));
        // الخط الكبير: تسمية النشط وحدها ظاهرة بحجم مقروء، وكل التبويبات تحتفظ باسمها
        // الكامل في Semantics وبهدف لمس لا يقل عن 48 ارتفاعًا.
        final compact = find.text(WaveNav.tabs[(i + 1) % 5].label).evaluate().isEmpty;
        if (c.$2 >= 1.5) expect(compact, isTrue);
        for (var k = 0; k < WaveNav.tabs.length; k++) {
          final l = WaveNav.tabs[k].label;
          if (compact && k != i) {
            expect(find.text(l), findsNothing);
          } else {
            final r = t.getRect(find.text(l));
            expect(bar.contains(r.topLeft) && bar.contains(r.bottomRight), isTrue, reason: 'label $l clipped at tab $i');
          }
          expect(t.getSemantics(find.byType(InkWell).at(k)).label, contains(l));
        }
        final inks = t.widgetList<InkWell>(find.byType(InkWell)).length;
        expect(inks, 5);
        for (final r in [for (final e in find.byType(InkWell).evaluate()) t.getRect(find.byWidget(e.widget))]) {
          expect(r.height >= 48 && r.width >= 47.99, isTrue, reason: "tap target ${r.width}x${r.height}");
        }
        if (compact) {
          final ys = [for (var k = 0; k < 5; k++) t.getCenter(find.byIcon(i == k ? WaveNav.tabs[k].activeIcon : WaveNav.tabs[k].icon)).dy];
          expect(ys.reduce((a, b) => a > b ? a : b) - ys.reduce((a, b) => a < b ? a : b) < 1.0, isTrue);
        }
      }
      await expectLater(
        find.byKey(const ValueKey('nav')),
        matchesGoldenFile(
          'goldens/wave_nav_narrow_${c.$1.toInt()}_x${c.$2}.png',
        ),
      );
      // أطول تسمية (التنبيهات) نشطة أيضًا.
      await t.pumpWidget(host(3, unread: 12, width: c.$1, scale: c.$2));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await expectLater(
        find.byKey(const ValueKey('nav')),
        matchesGoldenFile('goldens/wave_nav_alerts_${c.$1.toInt()}_x${c.$2}.png'),
      );
      await t.binding.setSurfaceSize(null);
      sem.dispose();
    });
  }

  /// تحقق عددي (لا بصري): الكنتور الخَصِر عند التسمية العريضة يحيط بالتسمية من الجانبين
  /// ولا يلمس حافة أيقونة الجار عند صف الأيقونات (البند المفتوح من مراجعة 10:42).
  testWidgets('waisted contour: numeric clearance both sides (320px, x2, alerts)', (t) async {
    await t.pumpWidget(host(3, width: 320, scale: 2.0));
    await t.pumpAndSettle();

    final paintFinder = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter != null && w.painter.runtimeType.toString() == '_BumpPainter',
    );
    expect(paintFinder, findsOneWidget);
    final paint = t.widget<CustomPaint>(paintFinder);
    final dynamic p = paint.painter;
    final size = t.getSize(paintFinder);
    final c = size.width / 2;

    final contour = WaveNav.contourForTest(
        size, p.half as double, p.shoulder as double, p.labelHalf as double, p.labelShift as double);
    final closed = Path.from(contour)
      ..lineTo(size.width * 8, size.height)
      ..lineTo(-size.width * 8, size.height)
      ..close();

    // جانب التسمية: نقطتان على بُعد نصف عرض التسمية +2 من المركز داخل نطاقها تُحاطان بالكنتور.
    final labelY = 52.0 + (p.labelShift as double) / 2 - 6;
    expect(closed.contains(Offset(c + (p.labelHalf as double) + 2, labelY)), isTrue,
        reason: 'حافة التسمية اليمنى داخل الكنتور');
    expect(closed.contains(Offset(c - (p.labelHalf as double) - 2, labelY)), isTrue,
        reason: 'حافة التسمية اليسرى داخل الكنتور');

    // جانب الأيقونات: حافة أيقونة الجار (tabWidth-12 عن المركز) عند صف الأيقونات خارج الكنتور.
    const iconY = 24.0;
    expect(closed.contains(Offset(c + size.width - 12, iconY)), isFalse,
        reason: 'حافة أيقونة الجار اليمنى بعيدة عن الكنتور');
    expect(closed.contains(Offset(c - size.width + 12, iconY)), isFalse,
        reason: 'حافة أيقونة الجار اليسرى بعيدة عن الكنتور');
  });
}
