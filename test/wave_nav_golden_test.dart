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

  // عرض ضيق (320) وخط كبير (1.5x و2x): لا overflow ولا قص، والتبويبات الخمسة كلها ظاهرة.
  for (final c in [(320.0, 1.0), (320.0, 2.0), (360.0, 1.5)]) {
    testWidgets('wave nav narrow ${c.$1} scale ${c.$2}', (t) async {
      await t.binding.setSurfaceSize(Size(c.$1, 100));
      for (var i = 0; i < 5; i++) {
        await t.pumpWidget(host(i, unread: 12, width: c.$1, scale: c.$2));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: 'overflow at tab $i');
        final bar = t.getRect(find.byKey(const ValueKey('nav')));
        final labels = [
          for (final l in WaveNav.tabs) t.getRect(find.text(l.label)),
        ];
        for (var a = 0; a < labels.length; a++) {
          expect(bar.contains(labels[a].center), isTrue);
          for (var b = a + 1; b < labels.length; b++) {
            expect(
              labels[a].overlaps(labels[b].deflate(0.5)),
              isFalse,
              reason: 'labels $a/$b overlap at tab $i',
            );
          }
        }
      }
      await expectLater(
        find.byKey(const ValueKey('nav')),
        matchesGoldenFile(
          'goldens/wave_nav_narrow_${c.$1.toInt()}_x${c.$2}.png',
        ),
      );
      await t.binding.setSurfaceSize(null);
    });
  }
}
