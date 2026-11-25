import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Unlocked extends LockController {
  @override
  LockState build() => LockState(enabled: false, hasPin: false, isLocked: false);
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    await _fonts();
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
  });


  for (final en in [false, true]) {
    for (final sc in [1.0, 2.0]) {
      testWidgets('shell 360x720 guest wallet gate en=$en x$sc', (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{'settings.language': en ? 'en' : 'ar'});
        tester.view.physicalSize = const Size(720, 1440);
        tester.view.devicePixelRatio = 2.0;
        tester.platformDispatcher.textScaleFactorTestValue = sc;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final portfolioDb = PortfolioDb.openAt(':memory:');
        final alertsDb = AlertsDb.openAt(':memory:');
        addTearDown(portfolioDb.close);
        addTearDown(alertsDb.close);
        final h = tester.ensureSemantics();
        await tester.pumpWidget(RepaintBoundary(key: const ValueKey('app'), child: ProviderScope(
          overrides: [
            lockProvider.overrideWith(() => _Unlocked()),
            spotProviderProvider.overrideWithValue(MockProvider()),
            portfolioDbProvider.overrideWith((ref) async => portfolioDb),
            alertsDbProvider.overrideWith((ref) async => alertsDb),
          ],
          child: const MizanApp(),
        )));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final names = en ? ['Home','Prices','Wallet','Alerts','More'] : ['الرئيسية','الأسعار','المحفظة','التنبيهات','المزيد'];
        for (final n in names) {
          expect(find.bySemanticsLabel(RegExp(n)), findsWidgets, reason: 'semantics label $n x$sc');
        }
        final homeX = tester.getCenter(find.bySemanticsLabel(RegExp(names[0])).last).dx;
        final moreX = tester.getCenter(find.bySemanticsLabel(RegExp(names[4])).last).dx;
        expect(en ? homeX < moreX : homeX > moreX, isTrue, reason: 'Home left in EN, right in AR');
        final navTop = tester.getTopLeft(find.byType(WaveNav)).dy;
        // يفتح التبويب ثم يمرّر لآخره ويتأكد أن كل الإجراءات السفلية فوق الشريط وقابلة للنقر فعلًا.
        Future<void> scrollEnd() async {
          if (find.byType(Scrollable).evaluate().isEmpty) return; // لا شيء يُمرَّر: المحتوى كله ظاهر.
          final sc = find.byType(Scrollable).last;
          await tester.drag(sc, const Offset(0, -3000));
          await tester.pumpAndSettle();
        }
        for (final gate in [2, 3]) {
          await tester.tap(find.bySemanticsLabel(RegExp(names[gate])).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '${names[gate]} gate must not overflow at 360x720 x$sc');
          await scrollEnd();
          for (final label in [en ? 'Sign in' : 'سجل الدخول', en ? 'Continue as guest' : 'كمّل كضيف']) {
            final f = find.text(label);
            expect(f, findsOneWidget, reason: '$label on ${names[gate]}');
            final r = tester.getRect(f);
            expect(r.bottom <= navTop + 0.5, isTrue, reason: '$label bottom ${r.bottom} must be above nav top $navTop (${names[gate]}, x$sc)');
            expect(r.top >= 0, isTrue);
          }
        }
        // الرئيسية/الأسعار/المزيد: آخر عنصر في القائمة بعد التمرير فوق الشريط.
        for (final tab in [0, 1, 4]) {
        await tester.tap(find.bySemanticsLabel(RegExp(names[tab])).last);
        await tester.pumpAndSettle();
        await scrollEnd();
        final list = find.byType(ListView);
        expect(list, findsWidgets, reason: '${names[tab]} is a ListView');
        final lv = tester.widget<ListView>(list.first);
        final navH = tester.view.physicalSize.height / tester.view.devicePixelRatio - navTop;
        final bottomPad = (lv.padding ?? EdgeInsets.zero).resolve(TextDirection.rtl).bottom;
        final pos = tester.state<ScrollableState>(find.descendant(of: list.first, matching: find.byType(Scrollable)).first).position;
        pos.jumpTo(pos.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(pos.pixels, pos.maxScrollExtent, reason: '${names[tab]} scrolled to its end');
        expect(bottomPad >= navH, isTrue, reason: '${names[tab]}: end-of-list padding $bottomPad must cover nav height $navH (x$sc)');
        }
        h.dispose();
      });
    }
  }
}
