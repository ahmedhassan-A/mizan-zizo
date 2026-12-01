import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// طلب أحمد (1 ديسمبر): في الوضع الفاتح شريط التنقل السفلي ما يبقاش أسود.
/// نرسمه فعلًا ونقيس سطوع بكسلات الشريط.
Future<double> _navLuminance(WidgetTester t, ThemeData theme) async {
  final key = GlobalKey();
  t.view.physicalSize = const Size(780, 400);
  t.view.devicePixelRatio = 2.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: theme,
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: RepaintBoundary(key: key, child: WaveNav(currentIndex: 0, onTap: (_) {})),
      ),
    ),
  ));
  await t.pump();
  final b = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  late ByteData data;
  late ui.Image img;
  await t.runAsync(() async {
    img = await b.toImage(pixelRatio: 1);
    data = (await img.toByteData())!;
  });
  // وسيط سطوع البكسلات المعتمة في النصف السفلي (الأيقونات أقلية فالوسيط هو سطح الشريط).
  final lum = <double>[];
  for (var x = 4; x < img.width; x += 6) {
    for (var y = (img.height * 0.55).round(); y < img.height - 2; y += 4) {
      final o = (y * img.width + x) * 4;
      if (data.getUint8(o + 3) < 250) continue; // شفاف: خارج الشريط
      lum.add((0.2126 * data.getUint8(o) + 0.7152 * data.getUint8(o + 1) + 0.0722 * data.getUint8(o + 2)) / 255);
    }
  }
  expect(lum.length, greaterThan(100), reason: 'لازم يكون فيه بكسلات معتمة كفاية للقياس');
  lum.sort();
  return lum[lum.length ~/ 2];
}

void main() {
  testWidgets('الوضع الفاتح: شريط التنقل فاتح (مش أسود)', (t) async {
    final l = await _navLuminance(t, MizanTheme.light());
    expect(l, greaterThan(0.8), reason: 'الشريط الفاتح لازم يطابق خلفية الثيم الفاتح');
  });
  testWidgets('الوضع الداكن: شريط التنقل يفضل داكن', (t) async {
    final l = await _navLuminance(t, MizanTheme.dark());
    expect(l, lessThan(0.25));
  });
}
