import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{}); // كل اختبار يبدأ من الافتراضي (الحالة السابقة كانت بتتسرب)
    await _fonts();
  });
  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    testWidgets('favorites panel $tag', (t) async {
      t.view.physicalSize = const Size(780, 1688);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('ar'),
          builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(s)), child: w!),
          home: Directionality(
              textDirection: TextDirection.rtl,
              child: const Scaffold(body: SingleChildScrollView(child: Card(child: FavoriteAssetsPanel())))),
        ),
      ));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('fav-GOLD_21'))); // اختيار حقيقي يتغير شكله
      await t.pumpAndSettle();
      expect(t.widget<FilterChip>(find.byKey(const Key('fav-GOLD_21'))).selected, isTrue);
      expect(t.widget<FilterChip>(find.byKey(const Key('fav-GOLD_14'))).selected, isFalse);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/favorites_$tag.png'));
    });
  }
}
