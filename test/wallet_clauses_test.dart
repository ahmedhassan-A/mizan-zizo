import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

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
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  Future<PortfolioDb> pump(WidgetTester t, PortfolioDb db) async {
    t.view.physicalSize = const Size(780, 1800);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: WalletHome())),
      ),
    ));
    await t.pumpAndSettle();
    return db;
  }

  testWidgets('7.4: الحالة الفارغة تدعو لإضافة أول قطعة فقط، بلا بطاقة ربح', (t) async {
    final db = await pump(t, PortfolioDb.openAt(':memory:'));
    expect(find.text('أضف أول قطعة'), findsOneWidget);
    expect(find.text('الربح/الخسارة'), findsNothing);
    db.close();
  });

  testWidgets('7.4: ضغط مطول > امسح > تأكيد > توست «تراجع» يعيد القطعة بنفس المعرف', (t) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'bx',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    await pump(t, db);
    expect(db.loadAll().map((b) => b.id), ['bx']);
    await t.longPress(find.textContaining('اشتريتها').first);
    await t.pumpAndSettle();
    expect(find.text('عدّل'), findsOneWidget);
    await t.tap(find.text('امسح'));
    await t.pumpAndSettle();
    expect(find.text('متأكد تمسح القطعة دي؟'), findsOneWidget);
    // «لأ» تُبقي القطعة.
    await t.tap(find.text('لأ'));
    await t.pumpAndSettle();
    expect(db.loadAll().map((b) => b.id), ['bx']);
    await t.longPress(find.textContaining('اشتريتها').first);
    await t.pumpAndSettle();
    await t.tap(find.text('امسح'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'امسح'));
    await t.pumpAndSettle();
    expect(db.loadAll(), isEmpty);
    expect(find.text('اتمسحت'), findsOneWidget);
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    expect(db.loadAll().map((b) => b.id), ['bx']);
    db.close();
  });

  testWidgets('تراجع حذف التنبيه يعيده (المتحكم لا يُقرأ بعد زوال الصف)', (t) async {
    t.view.physicalSize = const Size(780, 1800);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(AlertRule(
      id: 'r1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('5000'),
    ));
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        spotProviderProvider.overrideWithValue(MockProvider()),
        alertsDbProvider.overrideWith((ref) async => db),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: AlertsHome())),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.delete_outline));
    await t.pumpAndSettle();
    expect(db.loadRules(), isEmpty);
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    expect(db.loadRules().map((r) => r.id), ['r1']);
  });

  testWidgets('تراجع حذف الهدف من نموذج الهدف يعيده', (t) async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'bg',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('10'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
    await pump(t, db);
    await t.ensureVisible(find.text('جهاز'));
    await t.tap(find.text('جهاز'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('امسح الهدف'));
    await t.tap(find.text('امسح الهدف'));
    await t.pumpAndSettle();
    expect(db.loadGoals(), isEmpty);
    expect(find.text('اتمسح الهدف'), findsOneWidget);
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    expect(db.loadGoals().map((g) => g.id), ['g1']);
    db.close();
  });

  testWidgets('7.5: حدث غير مقروء موسوم بصريًا ونصيًا ويختفي الوسم بعد «تعليم الكل»', (t) async {
    t.view.physicalSize = const Size(780, 1800);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(AlertRule(
      id: 'r1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('5000'),
    ));
    db.recordEvent(AlertEvent(id: 'e1', alertId: 'r1', priceEgp: Decimal.parse('5100'), firedAt: kTestNow.subtract(const Duration(hours: 2))));
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        spotProviderProvider.overrideWithValue(MockProvider()),
        alertsDbProvider.overrideWith((ref) async => db),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: AlertsHome())),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('اتفعلت'));
    await t.pumpAndSettle();
    expect(find.textContaining('جديد ·'), findsOneWidget);
    await t.tap(find.text('تعليم الكل كمقروء'));
    await t.pumpAndSettle();
    expect(find.textContaining('جديد ·'), findsNothing);
  });
}
