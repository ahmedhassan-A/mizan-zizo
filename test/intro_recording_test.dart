import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/features/intro/launch_intro.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// مسجّل إطارات الافتتاحية: إطار كل ١٠٠ مللي ثانية عبر الدورة كاملة،
/// وتسلسل التخطي باللمس، ولقطة تقليل الحركة. الإطارات حتمية (زمن وهمي)
/// فتُقارن كذهبيات، وتُجمَّع خارجيًّا كفيديو دليل بصري.
Future<void> _loadArabicFonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
    'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
}

Widget _wrap(Widget child, {bool disableAnimations = false}) {
  return MaterialApp(
      debugShowCheckedModeBanner: false,
    theme: MizanTheme.dark(),
    locale: const Locale('ar'),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('ar')],
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    ),
  );
}

Future<void> _frame(WidgetTester tester, String name) {
  return expectLater(find.byType(Scaffold), matchesGoldenFile('goldens/rec/$name.png'));
}

/// الافتتاحية موقوفة؛ الاختبارات مجمّدة (مش محذوفة) لحد ما تتعاد كتابة الـgoldens.
const _introPaused = true;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadArabicFonts);

  // TODO(intro-paused): الافتتاحية موقوفة بقرار أحمد (رفض العملة/الجوهرة/الفيديو). الـgoldens قديمة؛ تُعاد كتابتها مع الافتتاحية الجديدة. لا تُحذف.
  testWidgets('تسجيل الدورة الكاملة: دخول، تأرجح، استواء، ظهور الاسم، خفوت', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 700));
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(LaunchIntro(onDone: () {})));
    await _frame(tester, 'run_f00');
    for (var ms = 100; ms <= 1600; ms += 100) {
      await tester.pump(const Duration(milliseconds: 100));
      await _frame(tester, 'run_f${(ms ~/ 100).toString().padLeft(2, '0')}');
    }
  }, skip: _introPaused);

  // TODO(intro-paused): الافتتاحية موقوفة بقرار أحمد (رفض العملة/الجوهرة/الفيديو). الـgoldens قديمة؛ تُعاد كتابتها مع الافتتاحية الجديدة. لا تُحذف.
  testWidgets('تسجيل التخطي باللمس', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 700));
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(LaunchIntro(onDone: () {})));
    await tester.pump(const Duration(milliseconds: 400));
    await _frame(tester, 'tap_f00_before');
    await tester.tap(find.byType(LaunchIntro));
    await tester.pump(const Duration(milliseconds: 16));
    await _frame(tester, 'tap_f01_skip');
    await tester.pump(const Duration(milliseconds: 100));
    await _frame(tester, 'tap_f02_gone');
  }, skip: _introPaused);

  testWidgets('تسجيل تقليل الحركة: لا افتتاحية إطلاقًا', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 700));
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(LaunchIntro(onDone: () {}), disableAnimations: true));
    await _frame(tester, 'reduced_f00');
  });
}
