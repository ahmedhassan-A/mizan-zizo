import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/nav/mizan_drawer.dart';
import 'package:mizan/src/theme/app_theme.dart';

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
  setUp(() async => _fonts());

  testWidgets('drawer at 320px / x2 text, light: scroll to bottom, no overflow', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(640, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final key = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.light(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          key: key,
          drawer: MizanDrawer(currentTab: 2, onTab: (_) {}),
          body: const SizedBox.shrink(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    key.currentState!.openDrawer();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/drawer_light_x2_top.png'));

    final scrollable = find.descendant(of: find.byType(Drawer), matching: find.byType(Scrollable)).first;
    for (var i = 0; i < 8; i++) {
      await tester.drag(scrollable, const Offset(0, -280));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    final terms = find.text('شروط الاستخدام');
    expect(terms, findsWidgets);
    expect(tester.getBottomLeft(terms.first).dy, lessThan(640),
        reason: 'last drawer item fully inside viewport at max scroll');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/drawer_light_x2_bottom.png'));
  });

  testWidgets('drawer shows quiet unread count on alerts item (Ember badge idiom)', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final key = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          key: key,
          drawer: MizanDrawer(currentTab: 0, onTab: (_) {}, unreadAlerts: 3),
          body: const SizedBox.shrink(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    key.currentState!.openDrawer();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // العدد الظاهر بجانب بند «التنبيهات» فقط، وبلا عدّاد عند الصفر.
    final alertsTile = find.byKey(const Key('drawer-alerts'));
    expect(find.descendant(of: alertsTile, matching: find.text('3')), findsOneWidget);
    expect(find.text('3'), findsOneWidget, reason: 'no count text anywhere else in the drawer');
    await expectLater(find.byType(Drawer), matchesGoldenFile('goldens/drawer_unread_badge.png'));
  });
}
