import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/features/intro/launch_intro.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// اختبارات افتتاحية الإطلاق: التوقيت، التخطي باللمس، واحترام تقليل الحركة،
/// ولقطات ذهبية بالخط العربي الحقيقي للتحقق البصري.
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('تكتمل تلقائيًّا بعد مدتها وتستدعي onDone', (tester) async {
    var done = false;
    await tester.pumpWidget(_wrap(LaunchIntro(onDone: () => done = true)));
    await tester.pump(const Duration(milliseconds: 1300));
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 1350));
    await tester.pump();
    expect(done, isTrue);
    expect(find.byType(LaunchIntro), findsOneWidget);
  });

  testWidgets('لمسة واحدة تتخطاها فورًا', (tester) async {
    var done = false;
    await tester.pumpWidget(_wrap(LaunchIntro(onDone: () => done = true)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(done, isFalse);
    await tester.tap(find.byType(LaunchIntro));
    await tester.pump();
    await tester.pump();
    expect(done, isTrue);
  });

  testWidgets('تقليل الحركة: لا تظهر وتنتهي فورًا', (tester) async {
    var done = false;
    await tester.pumpWidget(_wrap(LaunchIntro(onDone: () => done = true), disableAnimations: true));
    await tester.pump();
    expect(done, isTrue);
  });

  group('اللقطات الذهبية', () {
    setUpAll(_loadArabicFonts);

    testWidgets('لحظة الاستقرار: الجنيه مستوٍ عليه ميزان والاسم ظاهر', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 700));
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(LaunchIntro(onDone: () {})));
      // 75% من المدة: العارضة استوت والاسم ظهر تمامًا وقبل بدء الخفوت.
      await tester.pump(const Duration(milliseconds: 1900));
      await expectLater(find.byType(LaunchIntro), matchesGoldenFile('goldens/intro_settle.png'));
    });

    testWidgets('لحظة الدخول: الجنيه لسه بيسقط والاسم لم يظهر', (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 700));
      tester.view.physicalSize = const Size(390, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(LaunchIntro(onDone: () {})));
      await tester.pump(const Duration(milliseconds: 350));
      await expectLater(find.byType(LaunchIntro), matchesGoldenFile('goldens/intro_enter.png'));
    });

    for (final (ms, name) in [(450, 'intro_gem_appear'), (820, 'intro_gem_flare'), (1300, 'intro_gem_name'), (2100, 'intro_gem_final')]) {
      testWidgets('الجنيه عند $ms ms', (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 700));
        tester.view.physicalSize = const Size(390, 700);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_wrap(LaunchIntro(onDone: () {})));
        await tester.pump(Duration(milliseconds: ms));
        await expectLater(find.byType(LaunchIntro), matchesGoldenFile('goldens/$name.png'));
      });
    }
  });
}
