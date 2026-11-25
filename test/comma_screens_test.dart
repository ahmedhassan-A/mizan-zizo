import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/features/jewelry/jewelry_screen.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';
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

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: home)),
      ),
    );


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  for (final english in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      final hint = english ? 'Write decimals with a dot (1.5); a comma is only for thousands (1,500)' : 'الكسر بنقطة (1.5)، والفاصلة للآلاف فقط (1,500)';
      Future<void> setup(WidgetTester tester, Widget home) async {
        UiLang.english = english;
        addTearDown(() => UiLang.english = false);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.physicalSize = const Size(780, 8000);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(home, const []));
        await tester.pumpAndSettle();
      }

      testWidgets('zakat: "1,5" shows the hint, valid "1,500" does not (english=$english, x$scale)', (tester) async {
        await setup(tester, const ZakatScreen());
        await tester.enterText(find.byKey(const Key('zakat-field-cash')), '1,5');
        await tester.pumpAndSettle();
        expect(find.text(hint), findsOneWidget);
        expect(tester.takeException(), isNull);
        final r = tester.getRect(find.text(hint));
        expect(r.left >= 0 && r.right <= 390 + 0.5, isTrue, reason: '$r');
        expect(find.byKey(const Key('zakat-blocked')), findsOneWidget, reason: 'no result card while a field is rejected');
        expect(find.textContaining('زكاتك:'), findsNothing);
        expect(find.textContaining('Your zakat:'), findsNothing);
        Future<VoidCallback?> saveOnPressed() async {
          await tester.scrollUntilVisible(find.text(english ? 'Save calculation' : 'احفظ الحساب'), 400, scrollable: find.byType(Scrollable).first);
          final f = find.ancestor(of: find.text(english ? 'Save calculation' : 'احفظ الحساب'), matching: find.byWidgetPredicate((w) => w is FilledButton));
          final cb = tester.widget<FilledButton>(f).onPressed;
          await tester.scrollUntilVisible(find.byKey(const Key('zakat-field-cash')), -400, scrollable: find.byType(Scrollable).first);
          return cb;
        }
        expect(await saveOnPressed(), isNull, reason: 'save disabled while blocked');
        await tester.enterText(find.byKey(const Key('zakat-field-cash')), 'abc');
        await tester.pumpAndSettle();
        expect(find.text(english ? 'Enter a valid number' : 'اكتب رقمًا صحيحًا'), findsOneWidget);
        expect(find.byKey(const Key('zakat-blocked')), findsOneWidget);
        await tester.enterText(find.byKey(const Key('zakat-field-cash')), '1,500');
        await tester.pumpAndSettle();
        expect(find.text(hint), findsNothing);
        expect(find.byKey(const Key('zakat-blocked')), findsNothing, reason: '1,500 is valid grouping');
        expect(await saveOnPressed(), isNotNull);
        await tester.enterText(find.byKey(const Key('zakat-field-cash')), '');
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('zakat-blocked')), findsNothing, reason: 'empty keeps its meaning');
      });

      testWidgets('jewelry: "1,5" weight shows the hint instead of silently using zero (english=$english, x$scale)', (tester) async {
        await setup(tester, const JewelryScreen());
        await tester.enterText(find.byType(TextField).first, '1,5');
        await tester.pumpAndSettle();
        expect(find.text(hint), findsOneWidget);
        expect(tester.takeException(), isNull);
        final r = tester.getRect(find.text(hint));
        expect(r.left >= 0 && r.right <= 390 + 0.5, isTrue, reason: '$r');
        expect(find.byKey(const Key('jewelry-blocked')), findsOneWidget, reason: 'one blocked message replaces the invoice; karat table hidden too');
        expect(find.text('قيمة الذهب الخام'), findsNothing);
        expect(find.text('Raw gold value'), findsNothing);
        await tester.enterText(find.byType(TextField).first, '1.5');
        await tester.pumpAndSettle();
        expect(find.text(hint), findsNothing);
        expect(find.byKey(const Key('jewelry-blocked')), findsNothing);
        expect(find.text(english ? 'Raw gold value' : 'قيمة الذهب الخام'), findsOneWidget);
      });
    }
  }

  for (final w in ['0', '']) {
    testWidgets('jewelry: weight "$w" (empty or zero) renders without throwing and shows no scrap or loss lines', (tester) async {
      tester.view.physicalSize = const Size(780, 8000);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const JewelryScreen(), const []));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, w);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('jewelry-blocked')), findsNothing, reason: 'valid input is not blocked');
      expect(find.text('الخسارة مقابل الفاتورة'), findsNothing);
      expect(find.text('«لو هتبيع كسر»'), findsNothing);
      expect(find.text('قيمة الذهب الخام'), findsOneWidget, reason: 'invoice itself still renders');
    });
  }

  for (final key in ['g24', 'g21', 'g18', 'g14', 's999', 's925', 's800']) {
    testWidgets('zakat: rejected "1,5" in $key alone blocks the result, shows the field error, empty clears it', (tester) async {
      tester.view.physicalSize = const Size(780, 8000);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const ZakatScreen(), const []));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(Key('zakat-field-$key')), '1,5');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('zakat-blocked')), findsOneWidget);
      expect(find.byKey(Key('zakat-field-error-$key')), findsOneWidget);
      expect(tester.getSemantics(find.byKey(Key('zakat-field-$key'))).hint, contains('1.5'), reason: 'error is exposed to screen readers as the field hint');
      expect(find.text('الكسر بنقطة (1.5)، والفاصلة للآلاف فقط (1,500)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byKey(Key('zakat-field-$key')), '');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('zakat-blocked')), findsNothing);
      expect(find.byKey(Key('zakat-field-error-$key')), findsNothing);
    });
  }
}
