import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';
import 'package:mizan/src/features/jewelry/jewelry_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf']) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

Widget _app(Widget home, List<Override> overrides) {
  final en = UiLang.english;
  return ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        locale: Locale(en ? 'en' : 'ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar'), Locale('en')],
        home: Directionality(textDirection: en ? TextDirection.ltr : TextDirection.rtl, child: Scaffold(body: home)),
      ),
    );
}


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());
  for (final english in [false, true]) {
    final l = english ? 'en' : 'ar';
    Future<void> prep(WidgetTester tester, Size size, {double scale = 2.0}) async {
      UiLang.english = english;
      addTearDown(() => UiLang.english = false);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
    }

    testWidgets('EN/AR x2 360dp: jewelry has no overflow, making label not ellipsized ($l)', (tester) async {
      await prep(tester, const Size(720, 2600));
            await tester.pumpWidget(_app(const JewelryScreen(), const []));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '0,500');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (english) expect(find.text('Making (EGP/gram)'), findsOneWidget);
    });
    testWidgets('EN/AR x2 360dp: wallet add sheet has no overflow ($l)', (tester) async {
      await prep(tester, const Size(720, 2000));
      final db = PortfolioDb.openAt(':memory:');
      addTearDown(db.close);
      await tester.pumpWidget(_app(
        Builder(builder: (c) => TextButton(onPressed: () => showAddBagSheet(c), child: const Text('open'))),
        [portfolioDbProvider.overrideWith((ref) async => db)],
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '1,5');
      await tester.enterText(fields.at(1), '2,5');
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('zakat blocked at real 360x800 ($l, x2): error scrolls into view, Save disabled and reachable, no result card', (tester) async {
      await prep(tester, const Size(720, 1600));
      await tester.pumpWidget(_app(const ZakatScreen(), const []));
      await tester.pumpAndSettle();
      final field = find.byKey(const Key('zakat-field-s999'));
      await tester.scrollUntilVisible(field, 200, scrollable: find.byType(Scrollable).first);
      await tester.enterText(field, '1,5');
      await tester.pumpAndSettle();
      final err = find.byKey(const Key('zakat-field-error-s999'));
      await tester.scrollUntilVisible(err, 100, scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      final r = tester.getRect(err);
      expect(r.top >= 0 && r.bottom <= 800 && r.left >= 0 && r.right <= 360, isTrue, reason: 'error fully inside the 360x800 viewport, got $r');
      await tester.scrollUntilVisible(find.byKey(const Key('zakat-blocked')), -200, scrollable: find.byType(Scrollable).first);
      await tester.fling(find.byType(Scrollable).first, const Offset(0, 600), 2000);
      await tester.pumpAndSettle();
      final br = tester.getRect(find.byKey(const Key('zakat-blocked')));
      expect(br.top >= 0 && br.bottom <= 800 && br.right <= 360 && br.left >= 0, isTrue, reason: 'blocked card within viewport width, got $br');
      final save = find.widgetWithText(FilledButton, english ? 'Save calculation' : 'احفظ الحساب');
      await tester.scrollUntilVisible(find.text(english ? 'Save calculation' : 'احفظ الحساب'), 200, scrollable: find.byType(Scrollable).first);
      expect(save, findsOneWidget, reason: 'the zakat Save button');
      expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'Save disabled while a field is rejected');
      final mq = MediaQuery.of(tester.element(save));
      expect(mq.textScaler.scale(10), 20, reason: 'text scale x2 actually applied');
      expect(mq.size, const Size(360, 800), reason: 'logical viewport 360x800');
      expect(tester.takeException(), isNull);
    });
  }
}
