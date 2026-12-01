import 'dart:io';

import 'support/flutter_paths.dart';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/intro/launch_intro.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تسجيل مدمج: الافتتاحية فوق الشاشة الرئيسية الحقيقية، فيظهر الخفوت
/// وهو يكشف بيت التطبيق الفعلي لا خلفية اختبار فارغة. إطارات حتمية بزمن وهمي.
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
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

class _IntroOverHome extends StatefulWidget {
  const _IntroOverHome();

  @override
  State<_IntroOverHome> createState() => _IntroOverHomeState();
}

class _IntroOverHomeState extends State<_IntroOverHome> {
  bool _show = true;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: HomeScreen()),
        if (_show)
          Positioned.fill(
            child: LaunchIntro(onDone: () => setState(() => _show = false)),
          ),
      ],
    );
  }
}

/// الافتتاحية موقوفة؛ الاختبارات مجمّدة (مش محذوفة) لحد ما تتعاد كتابة الـgoldens.
const _introPaused = true;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadArabicFonts);

  // TODO(intro-paused): الافتتاحية موقوفة بقرار أحمد (رفض العملة/الجوهرة/الفيديو). الـgoldens قديمة؛ تُعاد كتابتها مع الافتتاحية الجديدة. لا تُحذف.
  testWidgets('الافتتاحية تكشف الشاشة الرئيسية الحقيقية عند الخفوت', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(780, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [spotProviderProvider.overrideWithValue(MockProvider())],
        child: MaterialApp(
      debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('ar'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('ar')],
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(body: _IntroOverHome()),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300)); // بيانات الرئيسية تستقر
    final marks = <int>[0, 300, 700, 1100, 1360, 1440, 1520, 1600, 1700];
    var elapsed = 0;
    for (var i = 0; i < marks.length; i++) {
      final step = marks[i] - elapsed;
      if (step > 0) await tester.pump(Duration(milliseconds: step));
      elapsed = marks[i];
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/rec/home_f${i.toString().padLeft(2, '0')}_${marks[i]}ms.png'),
      );
    }
  }, skip: _introPaused);
}
