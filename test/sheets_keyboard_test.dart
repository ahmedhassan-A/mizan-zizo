import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/wallet/wallet_goals_sales.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/flutter_paths.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf', 'assets/fonts/IBMPlexSansArabic-SemiBold.ttf']) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

/// نوافذ الإدخال السفلية مع لوحة المفاتيح مفتوحة وخط 2x على شاشة 360x640:
/// بلا استثناء، والتمرير يوصل إلى زر الحفظ/التأكيد فوق اللوحة.
/// وميض مؤشر النص يتبع الوقت المزيّف، وزمن التسوية يتفاوت مع قراءة ملفات الخطوط
/// الحقيقية (I/O خارج الوقت المزيّف)، فيتفاوت طور الوميض لقطةً بلقطة. نوحّد الطور
/// على منتصف نصف-الدورة الخافت (500م.ث ظاهر / 500م.ث خافت) حتى تكون اللقطة حتمية.
Future<void> _cursorHiddenPhase(WidgetTester tester) async {
  const period = 1000;
  const hiddenMid = 750;
  final ms = tester.binding.clock.now().millisecondsSinceEpoch % period;
  await tester.pump(Duration(milliseconds: (hiddenMid - ms) % period));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  final bag = Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1));

  Future<void> run(WidgetTester tester, void Function(BuildContext) open, String primaryText, {String? golden}) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 600); // لوحة 300 منطقي
    addTearDown(tester.view.reset);
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsert(bag);
    final adb = AlertsDb.openAt(':memory:');
    addTearDown(adb.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        spotProviderProvider.overrideWithValue(MockProvider()),
        portfolioDbProvider.overrideWith((ref) async => db),
        alertsDbProvider.overrideWith((ref) async => adb),
      ],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(builder: (c) => TextButton(onPressed: () => open(c), child: const Text('افتح'))),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    if (golden != null) {
      // يضغط الحفظ بلا إدخال ليظهر خطأ الحقول، ثم يلتقط أعلى النافذة وأسفلها كما يمرّرها المستخدم.
      final b = find.widgetWithText(FilledButton, primaryText);
      await tester.ensureVisible(b.first);
      await tester.tap(b.first, warnIfMissed: false);
      await tester.pumpAndSettle();
      final sc = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first;
      await tester.drag(sc, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await _cursorHiddenPhase(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${golden}_top.png'));
      await tester.drag(sc, const Offset(0, -3000));
      await tester.pumpAndSettle();
      await _cursorHiddenPhase(tester);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/${golden}_bottom.png'));
    }
    final primary = find.widgetWithText(FilledButton, primaryText);
    expect(primary, findsWidgets, reason: 'زر $primaryText غير موجود في النافذة');
    await tester.ensureVisible(primary.first);
    await tester.pumpAndSettle();
    final r = tester.getRect(primary.first);
    expect(r.height, greaterThanOrEqualTo(47.9));
    expect(r.bottom, lessThanOrEqualTo(640 - 300 + 0.5), reason: 'الزر تحت لوحة المفاتيح');
    expect(r.top, greaterThanOrEqualTo(0));
    expect(tester.takeException(), isNull);
  }

  testWidgets('نافذة إضافة قطعة', (tester) async => run(tester, (c) => showAddBagSheet(c), 'احفظ', golden: 'kb_addbag_x2'));
  testWidgets('نافذة هدف', (tester) async => run(tester, (c) => showGoalSheet(c), 'احفظ الهدف', golden: 'kb_goal_x2'));
  testWidgets('نافذة سجّل بيع', (tester) async => run(tester, (c) => showSaleSheet(c, bag), 'سجّل البيع', golden: 'kb_sale_x2'));
  testWidgets('نافذة تنبيه جديد', (tester) async => run(tester, (c) => showAddAlertSheet(c), 'احفظ التنبيه', golden: 'kb_alert_x2'));

  // إثبات تفاعلي: رسالة الخطأ المقتطعة عند حافة اللوحة في لقطة kb_alert_x2_top ليست عيبًا في التخطيط؛
  // تمرير المستخدم (ensureVisible) يُظهرها كاملة فوق اللوحة.
  testWidgets('نافذة تنبيه جديد: خطأ التحقق يُرى كاملًا فوق اللوحة بعد التمرير', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 600); // لوحة 300 منطقي
    addTearDown(tester.view.reset);
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsert(bag);
    final adb = AlertsDb.openAt(':memory:');
    addTearDown(adb.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        spotProviderProvider.overrideWithValue(MockProvider()),
        portfolioDbProvider.overrideWith((ref) async => db),
        alertsDbProvider.overrideWith((ref) async => adb),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(builder: (c) => TextButton(onPressed: () => showAddAlertSheet(c), child: const Text('افتح'))),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // الحفظ بلا إدخال يُظهر خطأ التحقق.
    final save = find.widgetWithText(FilledButton, 'احفظ التنبيه');
    await tester.ensureVisible(save.first);
    await tester.tap(save.first, warnIfMissed: false);
    await tester.pumpAndSettle();
    final err = find.text('الحد مش مظبوط');
    expect(err, findsOneWidget);
    // وضع اللقطة القديمة: التمرير لأقصى أعلى يترك الخطأ نصف-مقتطع عند حافة اللوحة.
    final sc = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first;
    await tester.drag(sc, const Offset(0, 3000));
    await tester.pumpAndSettle();
    // سحبة حقيقية صغيرة للأسفل (إيماءة مستخدم، لا تمرير برمجي) تُظهر الخطأ كاملًا فوق اللوحة
    // (0..340 منطقي = 640-300). لو السحبة لم تكفِ، الاختبار يفشل ويُثبت عيب تخطيط حقيقي.
    await tester.drag(sc, const Offset(0, -200));
    await tester.pumpAndSettle();
    await _cursorHiddenPhase(tester);
    final r = tester.getRect(err);
    expect(r.top, greaterThanOrEqualTo(0));
    expect(r.bottom, lessThanOrEqualTo(640 - 300 + 0.5), reason: 'رسالة الخطأ ما زالت تحت لوحة المفاتيح');
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/kb_alert_x2_error_visible.png'));
  });
}
