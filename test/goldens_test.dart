import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/painting.dart';
import 'dart:ui' show FontLoader;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart' hide GlobalMaterialLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/prices/prices_screen.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// لقطات ذهبية لأهم الشاشات — دليل بصري على التصميم قبل اعتماده.
/// تحميل خط IBM Plex Sans Arabic الحقيقي حتى تُرسم العربية فعليًّا.
Future<void> _loadArabicFonts() async {
  for (final entry in {
    'IBMPlexSansArabic': 'assets/fonts/IBMPlexSansArabic-Regular.ttf',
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
        MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12, 0)),
      ),
    ],
    child: MaterialApp(
      theme: MizanTheme.dark(),
      locale: const Locale('ar', 'EG'),
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar', 'EG')],
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    ),
  );
}

void main() {
  setUp(() async {
    await _loadArabicFonts();
  });

  final cases = <String, Widget>{
    'home': const HomeScreen(),
    'prices': const PricesScreen(),
    'zakat': const ZakatScreen(),
    'login': const LoginScreen(),
  };

  for (final entry in cases.entries) {
    testWidgets(entry.key, (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_wrap(entry.value));
      await tester.pump(const Duration(milliseconds: 300));
      await expectLater(
        find.byType(entry.value.runtimeType),
        matchesGoldenFile('goldens/${entry.key}.png'),
      );
    });
  }
}
