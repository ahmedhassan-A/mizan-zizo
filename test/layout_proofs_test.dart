// Committed bounded-layout regression proofs (reviewer-strengthened, batch 143):
//  1) login AR at 2x text on a short narrow device: bottom recovery/signup actions start
//     below the fold, become reachable by REAL drag gestures, and real taps act (toggle
//     switches to register mode - register-only state asserted absent before / present
//     after; recovery navigates to ForgotPasswordScreen, frame captured). Scope is AR
//     only (Directionality rtl, no EN claim).
//  2) zakat paper preview (the 209px row-overflow fix, cb97af4) at 2x text / 320px width,
//     EN under-review path: bounded composition, no overflow exception, the exact former-
//     overflow row dragged into view and captured.
//  3) legal terms/privacy AR and EN at 2x text: top AND bottom frames captured after real
//     drags; exceptions checked at both positions (EN frame embeds the canonical Arabic
//     original: mixed bidi).
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/features/auth/forgot_screen.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/features/auth/reset_password_screen.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/features/legal/legal_screen.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/features/zakat/zakat_pdf_sheet.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/flutter_paths.dart';

class _Gw implements AuthGateway {
  _Gw({this.cur});
  final AuthIdentity? cur;
  @override
  AuthIdentity? get current => cur;
  @override
  Stream<AuthIdentity?> get changes => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) async => throw const AuthFailure('x');
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String newPassword) async => throw UnimplementedError();
}

Future<void> _fonts() async {
  final l = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['Regular', 'Medium', 'SemiBold']) {
    l.addFont(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await l.load();
  final m = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await m.load();
}

Widget _frame(Widget child, {bool en = false, double scale = 2.0}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      locale: Locale(en ? 'en' : 'ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('ar')],
      builder: (c, ch) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: ch!),
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_fonts);

  testWidgets('login AR 2x text short viewport: bottom actions drag+tap reachable', (tester) async {
    tester.view.physicalSize = const Size(720, 1000);
    tester.view.devicePixelRatio = 2.0; // 360x500 logical: bottom actions start below the fold
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (c, s) =>
              const Directionality(textDirection: TextDirection.rtl, child: LoginScreen()),
          routes: [
            GoRoute(
                path: 'forgot-password',
                builder: (c, s) => const Directionality(
                    textDirection: TextDirection.rtl, child: ForgotPasswordScreen())),
          ]),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [authGatewayProvider.overrideWithValue(_Gw())],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!),
        routerConfig: router,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_2x_initial.png'));

    final forgot = find.widgetWithText(TextButton, 'نسيت كلمة السر؟');
    final toggle = find.widgetWithText(TextButton, 'اعمل حساب');
    expect(forgot, findsOneWidget);
    expect(toggle, findsOneWidget);
    // Register-only state absent BEFORE the tap (reviewer: no ambiguous findsWidgets).
    expect(find.text('إنشاء حساب'), findsNothing);

    final scroll = find.byType(SingleChildScrollView);
    var drags = 0;
    while (tester.getRect(toggle).center.dy > 460 && drags < 12) {
      await tester.drag(scroll, const Offset(0, -250));
      await tester.pump(const Duration(milliseconds: 300));
      drags++;
    }
    expect(drags, greaterThan(0), reason: 'short viewport must force real scrolling');
    expect(tester.getRect(toggle).center.dy, lessThan(460),
        reason: 'signup toggle must enter the viewport via real drag gestures');
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_2x_scrolled.png'));

    // Real tap on the toggle switches to register mode (register-only state now present).
    await tester.tap(toggle);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(find.text('إنشاء حساب'), findsWidgets,
        reason: 'register-only submit label must appear after the real tap');
    expect(forgot, findsNothing,
        reason: 'the recovery link is login-only and must disappear in register mode');
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_2x_register.png'));

    // Back to login mode, then a real tap on recovery navigates to ForgotPasswordScreen.
    await tester.ensureVisible(find.widgetWithText(TextButton, 'سجل الدخول'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(TextButton, 'سجل الدخول'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(forgot, findsOneWidget);
    await tester.tap(forgot);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(ForgotPasswordScreen), findsOneWidget,
        reason: 'real tap on recovery must navigate to the forgot-password screen');
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_2x_recovery_route.png'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('zakat paper preview (209px fix) 2x text 320px wide EN under-review', (tester) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    tester.view.physicalSize = const Size(640, 1600);
    tester.view.devicePixelRatio = 2.0; // 320x800 logical
    addTearDown(tester.view.reset);
    final inputs = ZakatInputs(
        goldGramsByKarat: {24: Decimal.parse('100')},
        silverGramsByPurity: {925: Decimal.parse('200')},
        cashEgp: Decimal.parse('50000'));
    final result = ZakatEngine().compute(inputs,
        gold24GramPriceEgp: Decimal.parse('4000'),
        goldGramPriceByKarat: {24: Decimal.parse('4000')},
        silverGramPriceByPurity: {925: Decimal.parse('46')});
    expect(result.hasExcludedWealthNote, isTrue);
    final data = buildZakatReportData(
        inputs: inputs,
        result: result,
        format: MizanFormat(MizanNumerals.latn),
        stamp: SourceStamp.global,
        capturedAt: DateTime.utc(2026, 11, 22, 12, 30),
        date: DateTime.utc(2026, 11, 22));
    await tester.pumpWidget(ProviderScope(
      child: _frame(Scaffold(
          body: SingleChildScrollView(
              child: Padding(padding: const EdgeInsets.all(16), child: ZakatPaperPreview(data: data)))),
          en: true),
    ));
    await tester.pumpAndSettle();
    final underReview = find.text('Under review - the calculation is not final').first;
    expect(underReview, findsOneWidget);
    expect(tester.takeException(), isNull,
        reason: 'no RenderFlex overflow at 2x text / 320px width');
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/proof_zakat_preview_en_underreview_2x_320.png'));
    // Drag the exact row that overflowed by 209px into view and capture it.
    final previewScroll = find.byType(SingleChildScrollView);
    var drags = 0;
    while ((tester.getRect(underReview).center.dy > 700 || tester.getRect(underReview).center.dy < 0) &&
        drags < 20) {
      await tester.drag(previewScroll, const Offset(0, -250));
      await tester.pumpAndSettle();
      drags++;
    }
    expect(drags, greaterThan(0));
    expect(tester.getRect(underReview).center.dy, inInclusiveRange(0, 700));
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/proof_zakat_preview_en_underreview_row_2x_320.png'));
  });

  testWidgets('login EN 2x real Locale host: bottom actions drag+tap reachable', (tester) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    tester.view.physicalSize = const Size(720, 1000);
    tester.view.devicePixelRatio = 2.0; // 360x500 logical: bottom actions start below the fold
    addTearDown(tester.view.reset);
    final router = GoRouter(routes: [
      GoRoute(
          path: '/',
          builder: (c, s) => const LoginScreen(),
          routes: [
            GoRoute(
                path: 'forgot-password',
                builder: (c, s) => const ForgotPasswordScreen()),
          ]),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [authGatewayProvider.overrideWithValue(_Gw())],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!),
        routerConfig: router,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_en_2x_initial.png'));

    final forgot = find.widgetWithText(TextButton, 'Forgot your password?');
    final toggle = find.widgetWithText(TextButton, 'Sign up');
    expect(forgot, findsOneWidget);
    expect(toggle, findsOneWidget);
    expect(find.text('Create account'), findsNothing,
        reason: 'register-only submit label must be absent before the tap');

    final scroll = find.byType(SingleChildScrollView);
    var drags = 0;
    while (tester.getRect(toggle).center.dy > 460 && drags < 12) {
      await tester.drag(scroll, const Offset(0, -250));
      await tester.pump(const Duration(milliseconds: 300));
      drags++;
    }
    expect(drags, greaterThan(0), reason: 'short viewport must force real scrolling');
    expect(tester.getRect(toggle).center.dy, lessThan(460));
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_en_2x_scrolled.png'));

    await tester.tap(toggle);
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(find.text('Create account'), findsOneWidget);
    expect(forgot, findsNothing);
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_en_2x_register.png'));

    await tester.ensureVisible(find.widgetWithText(TextButton, 'Sign in'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(TextButton, 'Sign in'));
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(forgot, findsOneWidget);
    await tester.tap(forgot);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_en_2x_recovery_route.png'));
    expect(tester.takeException(), isNull);
  });

  for (final en in [false, true]) {
    testWidgets('forgot password ${en ? "en" : "ar"} 2x 320px bounded incl. long success message',
        (tester) async {
      UiLang.english = en;
      addTearDown(() => UiLang.english = false);
      tester.view.physicalSize = const Size(640, 1000);
      tester.view.devicePixelRatio = 2.0; // 320x500 logical
      addTearDown(tester.view.reset);
      final router = GoRouter(routes: [
        GoRoute(
            path: '/',
            builder: (c, s) => Directionality(
                textDirection: en ? TextDirection.ltr : TextDirection.rtl,
                child: const ForgotPasswordScreen())),
        GoRoute(
            path: '/login',
            builder: (c, s) => Directionality(
                textDirection: en ? TextDirection.ltr : TextDirection.rtl,
                child: const LoginScreen())),
      ]);
      await tester.pumpWidget(ProviderScope(
        overrides: [authGatewayProvider.overrideWithValue(_Gw())],
        child: MaterialApp.router(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: Locale(en ? 'en' : 'ar'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('en'), Locale('ar')],
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!),
          routerConfig: router,
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'initial composition must not overflow');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_forgot_${en ? "en" : "ar"}_2x_320.png'));
      // Longest content path: the post-send guidance message.
      await tester.enterText(find.byType(TextField), 'someone@example.invalid');
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(
          find.text(en
              ? 'If this email is registered with us, a recovery link will be sent to it. Check your inbox and spam, and open the link on this phone.'
              : 'لو الإيميل ده مسجل عندنا، هيوصله رابط استرجاع. بص في الوارد والسبام وافتح الرابط من الموبايل ده.'),
          findsOneWidget);
      expect(tester.takeException(), isNull,
          reason: 'long success message must not overflow at 2x/320px');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_forgot_${en ? "en" : "ar"}_2x_320_sent.png'));
      // Reviewer 144: the sent frame alone does not prove the back-to-login link is
      // reachable. Drag the (post-fix scrollable) body to the bottom, assert the link is
      // inside the viewport, capture the decisive bottom frame, and really tap it.
      final backLink = find.widgetWithText(TextButton, en ? 'Back to sign in' : 'ارجع لتسجيل الدخول');
      expect(backLink, findsOneWidget);
      final bodyScroll = find.byType(Scrollable).first;
      final scrollable = tester.state<ScrollableState>(bodyScroll);
      var drags = 0;
      while (drags < 20 &&
          (tester.getRect(backLink).center.dy > 480 ||
              tester.getRect(backLink).center.dy < 0)) {
        final before = scrollable.position.pixels;
        await tester.drag(bodyScroll, const Offset(0, -250));
        await tester.pumpAndSettle();
        drags++;
        if ((scrollable.position.pixels - before).abs() < 0.5 &&
            tester.getRect(backLink).center.dy > 480) break;
      }
      expect(tester.getRect(backLink).center.dy, inInclusiveRange(0, 480),
          reason: 'back-to-login link must be reachable by real drags after the fix');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_forgot_${en ? "en" : "ar"}_2x_320_sent_bottom.png'));
      await tester.tap(backLink);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(LoginScreen), findsOneWidget,
          reason: 'real tap on back-to-login must navigate to the login screen');
      expect(tester.takeException(), isNull);
    });

    testWidgets('reset password ${en ? "en" : "ar"} 2x 320px: no-session and signed-in branches',
        (tester) async {
      UiLang.english = en;
      addTearDown(() => UiLang.english = false);
      tester.view.physicalSize = const Size(640, 1000);
      tester.view.devicePixelRatio = 2.0; // 320x500 logical
      addTearDown(tester.view.reset);
      Widget host(AuthGateway gw) => ProviderScope(
            overrides: [authGatewayProvider.overrideWithValue(gw)],
            child: _frame(
                Directionality(
                    textDirection: en ? TextDirection.ltr : TextDirection.rtl,
                    child: const ResetPasswordScreen()),
                en: en),
          );
      // No-session branch: guidance message + request-new-link button.
      await tester.pumpWidget(host(_Gw()));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reset-request-new-link')), findsOneWidget);
      expect(tester.takeException(), isNull);
      // Rect proof: the action is fully inside the 320x500 viewport, not clipped or off-edge.
      void insideViewport(Finder f, String what) {
        final r = tester.getRect(f);
        expect(r.left, greaterThanOrEqualTo(0), reason: '$what left edge inside viewport');
        expect(r.right, lessThanOrEqualTo(320), reason: '$what right edge inside viewport');
        expect(r.top, greaterThanOrEqualTo(0), reason: '$what top inside viewport');
        expect(r.bottom, lessThanOrEqualTo(500), reason: '$what bottom inside viewport');
      }

      insideViewport(find.byKey(const Key('reset-request-new-link')), 'request-new-link button');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_reset_${en ? "en" : "ar"}_2x_320_nosession.png'));
      // Signed-in branch: the form, with field-level errors after an invalid save attempt.
      await tester.pumpWidget(host(_Gw(cur: const AuthIdentity(userId: 'u1', email: 'a@b.c'))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('reset-save')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('reset-new-password')), 'short');
      await tester.tap(find.byKey(const Key('reset-save')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull,
          reason: 'error state must not overflow at 2x/320px');
      // Rect proof in the error state: password field and save button inside the viewport and
      // the button sits below the field (the error text must not push them over each other).
      insideViewport(find.byKey(const Key('reset-new-password')), 'new-password field');
      insideViewport(find.byKey(const Key('reset-save')), 'save button');
      expect(tester.getRect(find.byKey(const Key('reset-save'))).top,
          greaterThanOrEqualTo(tester.getRect(find.byKey(const Key('reset-new-password'))).bottom - 1),
          reason: 'save button must not overlap the password field in the error state');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_reset_${en ? "en" : "ar"}_2x_320_form_error.png'));
    });
  }

  for (final en in [false, true]) {
    testWidgets('zakat screen ${en ? "en" : "ar"} 2x 320px bounded composition top+bottom',
        (tester) async {
      UiLang.english = en;
      addTearDown(() => UiLang.english = false);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      tester.view.physicalSize = const Size(640, 1600);
      tester.view.devicePixelRatio = 2.0; // 320x800 logical
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [spotProviderProvider.overrideWithValue(MockProvider())],
        child: _frame(
            Directionality(
                textDirection: en ? TextDirection.ltr : TextDirection.rtl,
                child: const ZakatScreen()),
            en: en),
      ));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: 'top frame must not overflow at 2x/320px');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_zakat_screen_${en ? "en" : "ar"}_2x_320.png'));
      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
      var drags = 0;
      while (drags < 20) {
        final before = scrollable.position.pixels;
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -500));
        await tester.pump(const Duration(milliseconds: 300));
        drags++;
        if ((scrollable.position.pixels - before).abs() < 0.5) break;
      }
      expect(drags, greaterThan(0));
      expect(scrollable.position.pixels, greaterThan(0),
          reason: 'bottom frame must be a real scrolled position');
      expect(tester.takeException(), isNull, reason: 'bottom frame must not overflow at 2x/320px');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_zakat_screen_${en ? "en" : "ar"}_2x_320_bottom.png'));
      final fields = find.byType(TextField);
      // Reviewer 147: the cash label must never overlap its own field or the preceding
      // field/divider, unfocused AND focused. On the old floating-label layout the focused
      // label floated up into the purity-800 field; these rect assertions fail there.
      void assertCashLabelRects(String state) {
        final cashLabel =
            find.text(en ? 'Cash in Egyptian pounds' : 'النقد بالجنيه المصري');
        expect(cashLabel, findsOneWidget, reason: '$state: label must be on screen');
        final labelRect = tester.getRect(cashLabel);
        final cashRect = tester.getRect(fields.last);
        final prevRect = tester.getRect(fields.at(fields.evaluate().length - 2));
        expect(labelRect.bottom, lessThanOrEqualTo(cashRect.top + 1),
            reason: '$state: label must sit above its own field, not inside/overlapping it');
        expect(labelRect.top, greaterThanOrEqualTo(prevRect.bottom - 1),
            reason: '$state: label must not overlap the preceding field or its divider');
      }

      assertCashLabelRects('unfocused');
      // Reviewer 146: the wrapped label must not crowd out the input - focus the cash field
      // and really enter values at 320px/2x, then capture the focused state.
      await tester.enterText(fields.first, '100'); // karat 24 weight
      await tester.enterText(fields.last, '50000'); // cash
      // entering values re-lays out the page (result card grows): settle first, then bring the
      // field into view again so the tap is a real, hit-testable tap at the current position.
      await tester.pumpAndSettle();
      await tester.ensureVisible(fields.last);
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      final cashEditable = find.descendant(of: fields.last, matching: find.byType(EditableText));
      expect(tester.widget<EditableText>(cashEditable).focusNode.hasFocus, isFalse,
          reason: 'cash field starts unfocused before the real tap');
      await tester.tap(fields.last); // no warnIfMissed: the hit must land
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<EditableText>(cashEditable).focusNode.hasFocus, isTrue,
          reason: 'real tap must focus the cash field');
      assertCashLabelRects('focused');
      expect(tester.widget<TextField>(fields.first).controller!.text, '100');
      expect(tester.widget<TextField>(fields.last).controller!.text, '50000');
      expect(tester.takeException(), isNull,
          reason: 'focused field with entered value must not overflow at 2x/320px');
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('goldens/proof_zakat_screen_${en ? "en" : "ar"}_2x_320_input.png'));
    });
  }

  for (final en in [false, true]) {
    for (final (screen, name) in [(0, 'alerts'), (1, 'wallet')]) {
      testWidgets('$name home ${en ? "en" : "ar"} 2x 320px bounded top+bottom', (tester) async {
        UiLang.english = en;
        addTearDown(() => UiLang.english = false);
        SharedPreferences.setMockInitialValues(<String, Object>{});
        tester.view.physicalSize = const Size(640, 1600);
        tester.view.devicePixelRatio = 2.0; // 320x800 logical
        addTearDown(tester.view.reset);
        final overrides = <Override>[];
        if (screen == 0) {
          final db = AlertsDb.openAt(':memory:');
          addTearDown(db.close);
          db.upsertRule(AlertRule(
              id: 'a1', assetCode: 'GOLD_21', kind: AlertKind.threshold, direction: AlertDirection.above,
              thresholdEgp: Decimal.parse('4000'), lastTriggeredAt: DateTime.utc(2026, 11, 22, 10),
              createdAt: DateTime.utc(2026, 11, 19)));
          db.upsertRule(AlertRule(
              id: 'a2', assetCode: 'SILVER_999', kind: AlertKind.changePct, changePct: Decimal.parse('3'),
              basis: AlertBasis.sell, active: false, createdAt: DateTime.utc(2026, 11, 13)));
          db.recordEvent(AlertEvent(
              id: 'e1', alertId: 'a1', priceEgp: Decimal.parse('5000'), firedAt: DateTime.utc(2026, 11, 22, 14)));
          overrides.add(alertsDbProvider.overrideWith((ref) async => db));
        } else {
          final db = PortfolioDb.openAt(':memory:');
          addTearDown(db.close);
          db.upsert(Bag(
              id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('50'), paidEgpPerGram: Decimal.parse('3000'),
              makingPaidEgp: Decimal.parse('500'), boughtAt: DateTime.utc(2026, 10, 1), note: ''));
          db.upsert(Bag(
              id: 'b2', assetCode: 'GOLD_18', weightGrams: Decimal.parse('20'), paidEgpPerGram: Decimal.parse('3500'),
              boughtAt: DateTime.utc(2026, 9, 1), note: ''));
          overrides.add(portfolioDbProvider.overrideWith((ref) async => db));
        }
        await tester.pumpWidget(ProviderScope(
          overrides: [spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
          child: _frame(
              Directionality(
                  textDirection: en ? TextDirection.ltr : TextDirection.rtl,
                  child: Scaffold(body: screen == 0 ? const AlertsHome() : const WalletHome())),
              en: en),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'top frame must not overflow at 2x/320px');
        // Reviewer 151: the proof must show the SEEDED state, not an empty/loading one.
        expect(find.byType(CircularProgressIndicator), findsNothing,
            reason: '$name home must be loaded, not a spinner');
        expect(find.textContaining(en ? 'Gold 21k' : 'ذهب عيار 21'), findsWidgets,
            reason: 'seeded Gold 21k row/rule must be present in the top frame');
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/proof_${name}_${en ? "en" : "ar"}_2x_320.png'));
        final scrollables = find.byType(Scrollable);
        expect(scrollables, findsWidgets,
            reason: 'bottom proof needs a real Scrollable, not a silent skip');
        {
          final scrollable = tester.state<ScrollableState>(scrollables.first);
          var drags = 0;
          while (drags < 20) {
            final before = scrollable.position.pixels;
            await tester.drag(scrollables.first, const Offset(0, -500));
            await tester.pumpAndSettle();
            drags++;
            if ((scrollable.position.pixels - before).abs() < 0.5) break;
          }
          expect(drags, greaterThan(1), reason: 'real drags must have scrolled the page');
          expect(scrollable.position.pixels, greaterThan(0), reason: 'bottom frame must be a scrolled position');
          expect(scrollable.position.pixels, scrollable.position.maxScrollExtent,
              reason: 'bottom frame must be the real end of the scroll extent');
          expect(tester.takeException(), isNull, reason: 'bottom frame must not overflow at 2x/320px');
          if (name == 'wallet') {
            expect(find.textContaining(en ? 'Gold 18k' : 'ذهب عيار 18'), findsWidgets,
                reason: 'seeded second bag must be present at the bottom');
          }
          await expectLater(find.byType(MaterialApp),
              matchesGoldenFile('goldens/proof_${name}_${en ? "en" : "ar"}_2x_320_bottom.png'));
        }
      });
    }
  }

  for (final (kind, name) in [(LegalKind.terms, 'terms'), (LegalKind.privacy, 'privacy')]) {
    for (final en in [false, true]) {
      testWidgets('legal_$name ${en ? "en" : "ar"} 2x text top+bottom', (tester) async {
        UiLang.english = en;
        addTearDown(() => UiLang.english = false);
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0; // 390x844 logical
        addTearDown(tester.view.reset);
        await tester.pumpWidget(ProviderScope(child: _frame(LegalScreen(kind: kind), en: en)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'no overflow at the top frame');
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/proof_legal_${name}_${en ? "en" : "ar"}_2x.png'));
        // Reviewer: the long legal body must also be checked at the BOTTOM after real drags.
        final list = find.byType(ListView);
        final scrollable = tester.state<ScrollableState>(find.byType(Scrollable).first);
        var drags = 0;
        while (drags < 20) {
          final before = scrollable.position.pixels;
          await tester.drag(list, const Offset(0, -600));
          await tester.pumpAndSettle();
          drags++;
          if ((scrollable.position.pixels - before).abs() < 0.5) break;
        }
        expect(drags, greaterThan(0));
        expect(scrollable.position.pixels, greaterThan(0),
            reason: 'bottom frame must be a real scrolled position');
        expect(tester.takeException(), isNull, reason: 'no overflow at the bottom frame');
        // Rect proof: bottom is the real end of the extent; the sources text and its card are
        // fully inside the 390x844 viewport and the text sits inside its card.
        expect(scrollable.position.pixels, scrollable.position.maxScrollExtent,
            reason: 'bottom frame must be the end of the scroll extent');
        final srcRect = tester.getRect(find.byKey(const ValueKey('legal-sources')));
        // سطح البطاقة المرسوم (DecoratedBox داخل MizanCard)، لا حدود MizanCard الخارجية التي تشمل هامش 4dp.
        final cardRect = tester.getRect(find
            .descendant(
                of: find.ancestor(
                    of: find.byKey(const ValueKey('legal-sources')), matching: find.byType(MizanCard)),
                matching: find.byType(DecoratedBox))
            .first);
        expect(srcRect.left, greaterThanOrEqualTo(cardRect.left), reason: 'sources text inside card (left)');
        expect(srcRect.right, lessThanOrEqualTo(cardRect.right), reason: 'sources text inside card (right)');
        expect(srcRect.bottom, lessThanOrEqualTo(cardRect.bottom), reason: 'sources text inside card (bottom)');
        expect(cardRect.left, greaterThanOrEqualTo(0));
        expect(cardRect.right, lessThanOrEqualTo(390));
        expect(cardRect.bottom, lessThanOrEqualTo(844), reason: 'last card fully reachable at the bottom');
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/proof_legal_${name}_${en ? "en" : "ar"}_2x_bottom.png'));
      });
    }
  }
}
