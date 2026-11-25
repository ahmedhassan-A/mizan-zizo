import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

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
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async {
    await _fonts();
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
  });


  for (final en in [false, true]) {
    for (final sc in [1.0, 2.0]) {
      testWidgets('signed-in shell 360x720 all tabs en=$en x$sc', (tester) async {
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
        await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('app'),
          child: ProviderScope(
            overrides: [
              lockProvider.overrideWith(() => _Unlocked()),
              authProvider.overrideWith(_SignedIn.new),
              spotProviderProvider.overrideWithValue(MockProvider()),
              portfolioDbProvider.overrideWith((ref) async => portfolioDb),
              alertsDbProvider.overrideWith((ref) async => alertsDb),
            ],
            child: const MizanApp(),
          ),
        ));
        await tester.pumpAndSettle();
        final names = en ? ['Home', 'Prices', 'Wallet', 'Alerts', 'More'] : ['الرئيسية', 'الأسعار', 'المحفظة', 'التنبيهات', 'المزيد'];
        final navTop = tester.getTopLeft(find.byType(WaveNav)).dy;
        final viewH = tester.view.physicalSize.height / tester.view.devicePixelRatio;
        for (var k = 0; k < 5; k++) {
          await tester.tap(find.bySemanticsLabel(RegExp(names[k])).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '${names[k]} signed-in must not overflow (en=$en x$sc)');
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isNotEmpty) {
            final pos = tester.state<ScrollableState>(scrollables.first).position;
            if (pos.axis == Axis.vertical) {
              pos.jumpTo(pos.maxScrollExtent);
              await tester.pumpAndSettle();
            }
          }
          // كل نص ظاهر كليًا داخل الشاشة بعد التمرير لآخره يقع فوق الشريط (آخر صف لا يغطيه الشريط).
          var worst = 0.0;
          var checked = 0;
          final horizontal = <String>[];
          for (final e in find.descendant(of: find.byType(Scaffold).first, matching: find.byType(Text)).evaluate()) {
            final box = e.renderObject as RenderBox?;
            if (box == null || !box.attached || !box.hasSize) continue;
            final r = box.localToGlobal(Offset.zero) & box.size;
            if (r.top < 0 || r.bottom > viewH || r.top >= navTop) continue; // خارج الشاشة أو داخل الشريط نفسه
            checked++;
            if (r.left < -0.5 || r.right > 360.5) horizontal.add('${(e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText()} l=${r.left.toStringAsFixed(1)} r=${r.right.toStringAsFixed(1)}');
            if (r.bottom > worst) worst = r.bottom;
          }
          expect(horizontal, isEmpty, reason: '${names[k]}: text beyond the 360dp width (en=$en x$sc)');
          expect(checked > 0, isTrue, reason: '${names[k]}: no visible text measured (vacuous check)');
          expect(worst <= navTop + 0.5, isTrue, reason: '${names[k]}: lowest visible text bottom $worst must be above nav top $navTop (en=$en x$sc, checked $checked)');
        }
        h.dispose();
      });
    }
  }
}
