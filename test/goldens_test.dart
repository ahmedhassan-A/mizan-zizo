import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/jewelry/jewelry_screen.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/features/prices/asset_screen.dart';
import 'package:mizan/src/features/prices/prices_screen.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';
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

Widget _wrap(Widget child) {
  return ProviderScope(
    overrides: [
      spotProviderProvider.overrideWithValue(
        MockProvider(),
      ),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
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
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async {
    await _loadArabicFonts();
  });

  final cases = <String, Widget>{
    'home': const HomeScreen(),
    'prices': const PricesScreen(),
    'zakat': const ZakatScreen(),
    'login': const LoginScreen(),
    'jewelry': const JewelryScreen(),
    'more': const MoreScreen(),
    'asset_gold21': const AssetScreen(code: 'GOLD_21'),
  };

  for (final entry in cases.entries) {
    testWidgets(entry.key, (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(entry.value));
      await tester.pump(const Duration(milliseconds: 300));
      if (entry.key == 'asset_gold21') await tester.pump(const Duration(milliseconds: 300)); // سجل الأسعار يُقرأ async
      await expectLater(
        find.byType(entry.value.runtimeType),
        matchesGoldenFile('goldens/${entry.key}.png'),
      );
    });
  }
}
