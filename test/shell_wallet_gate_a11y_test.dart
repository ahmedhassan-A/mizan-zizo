import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart' show kMaxContentWidth;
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
        await tester.tap(find.bySemanticsLabel(RegExp(names[2])).last);
        await tester.pumpAndSettle();
        expect(find.descendant(of: find.byType(AppBar), matching: find.text(names[2])), findsWidgets);
        expect(tester.takeException(), isNull, reason: 'wallet guest gate must not overflow at 360x720 x$sc');
        // الزر قابل للوصول بالتمرير فوق الشريط السفلي.
        final signIn = find.text(en ? 'Sign in' : 'سجل الدخول');
        await tester.ensureVisible(signIn);
        await tester.pumpAndSettle();
        final bottom = tester.getBottomLeft(signIn).dy;
        final navTop = tester.getTopLeft(find.byType(WaveNav)).dy;
        expect(bottom <= navTop + 1, isTrue, reason: 'Sign in not covered by nav: $bottom vs $navTop');
        h.dispose();
      });
    }
  }
}
