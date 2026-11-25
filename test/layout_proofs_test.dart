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
import 'package:mizan/src/features/auth/forgot_screen.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/features/legal/legal_screen.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/features/zakat/zakat_pdf_sheet.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/flutter_paths.dart';

class _Gw implements AuthGateway {
  @override
  AuthIdentity? get current => null;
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
    final toggle = find.widgetWithText(TextButton, 'جديد هنا؟ اعمل حساب');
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
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('إنشاء حساب'), findsOneWidget,
        reason: 'register-only submit label must appear after the real tap');
    expect(forgot, findsNothing,
        reason: 'the recovery link is login-only and must disappear in register mode');
    await expectLater(find.byType(Scaffold).first,
        matchesGoldenFile('goldens/proof_login_2x_register.png'));

    // Back to login mode, then a real tap on recovery navigates to ForgotPasswordScreen.
    await tester.tap(find.widgetWithText(TextButton, 'عندك حساب؟ سجل الدخول'));
    await tester.pump(const Duration(milliseconds: 300));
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
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/proof_legal_${name}_${en ? "en" : "ar"}_2x_bottom.png'));
      });
    }
  }
}
