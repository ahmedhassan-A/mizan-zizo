import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لقطات ذهبية لأهم الشاشات — دليل بصري على التصميم قبل اعتماده.
/// تحميل خط IBM Plex Sans Arabic الحقيقي حتى تُرسم العربية فعليًّا.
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
  for (final entry in {
    'MaterialIcons': materialIconsPath(),
  }.entries) {
    final loader = services.FontLoader(entry.key)
      ..addFont(File(entry.value).readAsBytes().then((bytes) => bytes.buffer.asByteData()));
    await loader.load();
  }
}

Widget _wrap(Widget child, double scale) {
  return ProviderScope(
    overrides: [
      spotProviderProvider.overrideWithValue(
        MockProvider(),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'settings.homeAssets': <String>['GOLD_21', 'GOLD_14', 'EUR'],
    });
    await _loadArabicFonts();
  });
  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    testWidgets('home after choosing favorites $tag', (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_wrap(const HomeScreen(), s));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('يورو'), findsOneWidget);
      expect(find.text('ذهب عيار 14'), findsOneWidget);
      expect(find.text('دولار أمريكي'), findsNothing, reason: 'USD غير مختار');
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/favorites_home_$tag.png'));
    });
    testWidgets('more scrolled bottom $tag', (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_wrap(const MoreScreen(), s));
      await t.pump(const Duration(milliseconds: 300));
      await t.drag(find.byType(ListView).first, const Offset(0, -6000));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/more_bottom_$tag.png'));
    });
  }
}
