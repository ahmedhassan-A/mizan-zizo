import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/flutter_paths.dart';

Future<void> _fonts() async {
  final l = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
    'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
  ]) {
    l.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await l.load();
  final i = services.FontLoader('MaterialIcons')
    ..addFont(
      File(materialIconsPath())
          .readAsBytes()
          .then((b) => b.buffer.asByteData()),
    );
  await i.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async => _fonts());
  final outDir = Platform.environment['BADGE_SHOTS'];

  Widget host(int unread, TextDirection dir, double width, double scale) =>
      MediaQuery(
        data: MediaQueryData(
          size: Size(width, 100),
          textScaler: TextScaler.linear(scale),
        ),
        child: MaterialApp(
          theme: MizanTheme.dark(),
          debugShowCheckedModeBanner: false,
          home: Directionality(
            textDirection: dir,
            child: Scaffold(
              backgroundColor: const Color(0xFF0A0C0F),
              body: Align(
                alignment: Alignment.bottomCenter,
                child: RepaintBoundary(
                  key: const ValueKey('nav'),
                  child: WaveNav(
                    currentIndex: 0,
                    onTap: (_) {},
                    unreadAlerts: unread,
                    mirrored: dir == TextDirection.ltr,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

  for (final dir in [TextDirection.rtl, TextDirection.ltr]) {
    for (final (w, sc) in [(390.0, 1.0), (320.0, 2.0)]) {
      for (final n in [5, 42, 150]) {
        final shown = n > 99 ? '99+' : '$n';
        testWidgets(
          'badge $n ($shown) ${dir.name} w$w x$sc fits, no overflow, count in semantics',
          (t) async {
            final h = t.ensureSemantics();
            await t.binding.setSurfaceSize(Size(w, 100));
            await t.pumpWidget(host(n, dir, w, sc));
            await t.pumpAndSettle();
            expect(t.takeException(), isNull);
            final b = t.getRect(find.text(shown));
            final nav = t.getRect(find.byKey(const ValueKey('nav')));
            expect(b.left, greaterThanOrEqualTo(nav.left));
            expect(b.right, lessThanOrEqualTo(nav.right));
            expect(b.top, greaterThanOrEqualTo(nav.top));
            // الشارة لا تتجاوز عرض تبويبها (خمسة تبويبات متساوية).
            expect(b.width, lessThanOrEqualTo(nav.width / 5));
            // العدد الفعلي في الوصول (لا «99+» فقط).
            expect(
              find.bySemanticsLabel(RegExp('$n (غير مقروء|unread)')),
              findsOneWidget,
            );
            if (outDir != null) {
              await t.runAsync(() async {
                final r = t.renderObject(
                  find.byKey(const ValueKey('nav')),
                ) as RenderRepaintBoundary;
                final img = await r.toImage(pixelRatio: 3);
                final bytes = await img.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                File(
                  '$outDir/badge_${dir.name}_w${w.toInt()}_x${sc.toInt()}_$n.png',
                ).writeAsBytesSync(bytes!.buffer.asUint8List());
              });
            }
            await t.binding.setSurfaceSize(null);
            h.dispose();
          },
        );
      }
    }
  }
}
