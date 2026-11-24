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
      debugShowCheckedModeBanner: false,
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
      debugShowCheckedModeBanner: false,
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
      debugShowCheckedModeBanner: false,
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

  PortfolioDb seeded() {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'bx',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    return db;
  }

  testWidgets('فشل تسجيل البيع: لا نجاح معروض، لا أثر جزئي، المدخلات باقية، والزر يعود', (t) async {
    final db = seeded();
    // يفشل تحديث القطعة بعد إدخال البيع داخل نفس المعاملة: يثبت أن التراجع كامل.
    db.connection.execute("CREATE TRIGGER fail_bag_update BEFORE UPDATE ON bags BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await pump(t, db);
    await t.longPress(find.textContaining('اشتريتها').first);
    await t.pumpAndSettle();
    await t.tap(find.text('سجّل بيع'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'الكمية المباعة بالجرام'), '10');
    await t.enterText(find.widgetWithText(TextFormField, 'إجمالي البيع بالجنيه'), '40000');
    await t.tap(find.widgetWithText(FilledButton, 'سجّل البيع'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error')), findsOneWidget);
    expect(find.textContaining('اتسجل البيع'), findsNothing);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sale_save_failed.png'));
    expect(db.loadSales(), isEmpty, reason: 'لا بيع بلا أثره على القطعة');
    expect(db.loadAll().single.weightGrams, Decimal.parse('50'));
    expect(find.text('10'), findsOneWidget, reason: 'المدخلات لم تضِع');
    final btn = t.widget<FilledButton>(find.widgetWithText(FilledButton, 'سجّل البيع'));
    expect(btn.onPressed, isNotNull, reason: 'لا يبقى الحفظ عالقًا');
    expect(t.takeException(), isNull);
    // بعد زوال العطل يعمل نفس الضغط بنجاح واحد فقط.
    db.connection.execute('DROP TRIGGER fail_bag_update');
    await t.tap(find.widgetWithText(FilledButton, 'سجّل البيع'));
    await t.pumpAndSettle();
    expect(db.loadSales(), hasLength(1));
    expect(db.loadAll().single.weightGrams, Decimal.parse('40'));
    db.close();
  });

  testWidgets('فشل حفظ تعديل القطعة: رسالة داخل الورقة، لا إغلاق، لا تغيير، الزر يعود', (t) async {
    final db = seeded();
    db.connection.execute("CREATE TRIGGER fail_bag_upd BEFORE UPDATE ON bags BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await pump(t, db);
    await t.longPress(find.textContaining('اشتريتها').first);
    await t.pumpAndSettle();
    await t.tap(find.text('عدّل'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'الوزن بالجرام'), '45');
    await t.tap(find.widgetWithText(FilledButton, 'احفظ'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error')), findsOneWidget);
    expect(db.loadAll().single.weightGrams, Decimal.parse('50'));
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'احفظ')).onPressed, isNotNull);
    expect(t.takeException(), isNull);
    db.close();
  });

  testWidgets('فشل حفظ الهدف وحذفه: رسالة داخل الورقة، لا إغلاق، لا تغيير، الزر يعود', (t) async {
    final db = seeded();
    db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
    db.connection.execute("CREATE TRIGGER fail_goal_upd BEFORE UPDATE ON goals BEGIN SELECT RAISE(ABORT, 'disk'); END");
    db.connection.execute("CREATE TRIGGER fail_goal_del BEFORE DELETE ON goals BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await pump(t, db);
    await t.ensureVisible(find.text('جهاز'));
    await t.tap(find.text('جهاز'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextFormField, 'اسم الهدف (اختياري)'), 'جديد');
    await t.tap(find.widgetWithText(FilledButton, 'احفظ الهدف'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error')), findsOneWidget);
    expect(db.loadGoals().single.name, 'جهاز');
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'احفظ الهدف')).onPressed, isNotNull);
    await t.ensureVisible(find.text('امسح الهدف'));
    await t.tap(find.text('امسح الهدف'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error')), findsOneWidget, reason: 'الورقة مفتوحة والخطأ ظاهر');
    expect(find.text('اتمسح الهدف'), findsNothing);
    expect(db.loadGoals().map((g) => g.id), ['g1']);
    expect(t.takeException(), isNull);
    db.close();
  });

  testWidgets('7.4: رسائل الحقول المصرية تظهر وتمنع الحفظ، ثم إدخال صحيح يحفظ', (t) async {
    final db = PortfolioDb.openAt(':memory:');
    await pump(t, db);
    await t.tap(find.text('أضف أول قطعة'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'احفظ'));
    await t.pumpAndSettle();
    expect(find.text('الوزن لازم يكون أكبر من صفر'), findsOneWidget);
    expect(find.text('سعر الشراء مش مظبوط'), findsOneWidget);
    expect(db.loadAll(), isEmpty);
    // فوق السقف (100 كجم) ومصنعية غير رقمية.
    await t.enterText(find.widgetWithText(TextFormField, 'الوزن بالجرام'), '100001');
    await t.enterText(find.widgetWithText(TextFormField, 'سعر الجرام عند الشراء'), '0');
    await t.enterText(find.widgetWithText(TextFormField, 'المصنعية المدفوعة (اختياري)'), 'abc');
    await t.tap(find.widgetWithText(FilledButton, 'احفظ'));
    await t.pumpAndSettle();
    expect(find.text('الوزن لازم يكون أكبر من صفر'), findsOneWidget);
    expect(find.text('سعر الشراء مش مظبوط'), findsOneWidget);
    expect(find.text('المصنعية مش مظبوطة'), findsOneWidget);
    expect(db.loadAll(), isEmpty);
    // صحيح، والمصنعية اختيارية.
    await t.enterText(find.widgetWithText(TextFormField, 'الوزن بالجرام'), '50');
    await t.enterText(find.widgetWithText(TextFormField, 'سعر الجرام عند الشراء'), '3000');
    await t.enterText(find.widgetWithText(TextFormField, 'المصنعية المدفوعة (اختياري)'), '');
    await t.tap(find.widgetWithText(FilledButton, 'احفظ'));
    await t.pumpAndSettle();
    expect(db.loadAll().single.weightGrams, Decimal.parse('50'));
    db.close();
  });

  group('هدف على أصل محدد', () {
    testWidgets('هدف جديد: الاختيار الافتراضي عيار 21 ظاهر، ويُحفظ بالأصل المختار (24) لا بالمعدن', (t) async {
      final db = seeded();
      await pump(t, db);
      await t.ensureVisible(find.text('حدد هدفك'));
      await t.tap(find.text('حدد هدفك'));
      await t.pumpAndSettle();
      expect(find.text('ذهب عيار 21'), findsWidgets, reason: 'الافتراضي ظاهر للمستخدم');
      await t.tap(find.byKey(const Key('goal-asset')));
      await t.pumpAndSettle();
      await t.tap(find.text('ذهب عيار 24').last);
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'الوزن المستهدف بالجرام'), '40');
      await t.tap(find.widgetWithText(FilledButton, 'احفظ الهدف'));
      await t.pumpAndSettle();
      final g = db.loadGoals().single;
      expect(g.assetCode, 'GOLD_24');
      expect(g.metal, 'GOLD');
      expect(g.targetGrams, Decimal.parse('40'));
      expect(t.takeException(), isNull);
      db.close();
    });

    testWidgets('بطاقة هدف عيار 21 بحيازة 50 جم من 21: 50%؛ وهدف عيار 24 لا يعدّها', (t) async {
      final db = seeded();
      db.upsertGoal(Goal(id: 'g21', metal: 'GOLD', assetCode: 'GOLD_21', targetGrams: Decimal.parse('100'), name: 'جواز'));
      db.upsertGoal(Goal(id: 'g24', metal: 'GOLD', assetCode: 'GOLD_24', targetGrams: Decimal.parse('100'), name: 'سبيكة'));
      await pump(t, db);
      await t.ensureVisible(find.text('جواز'));
      expect(find.textContaining('فاضل 50'), findsOneWidget);
      await t.ensureVisible(find.text('سبيكة'));
      expect(find.textContaining('لسه مضفتش قطعة ذهب عيار 24'), findsOneWidget);
      expect(find.byKey(const Key('legacy-goal-note')), findsNothing);
      db.close();
    });

    testWidgets('هدف قديم: ملاحظة صريحة، وحفظه بلا تغيير في الأصل يُبقيه قديمًا (لا تحويل صامت)', (t) async {
      final db = seeded();
      db.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
      await pump(t, db);
      await t.ensureVisible(find.text('جهاز'));
      expect(find.byKey(const Key('legacy-goal-note')), findsOneWidget);
      await t.tap(find.text('جهاز'));
      await t.pumpAndSettle();
      expect(find.textContaining('هدف قديم'), findsWidgets);
      expect(find.textContaining('من كل العيارات'), findsOneWidget);
      expect(find.textContaining('الأصل ده بس'), findsNothing);
      await t.enterText(find.widgetWithText(TextFormField, 'الوزن المستهدف بالجرام'), '120');
      await t.tap(find.widgetWithText(FilledButton, 'احفظ الهدف'));
      await t.pumpAndSettle();
      final g = db.loadGoals().single;
      expect(g.assetCode, isNull);
      expect(g.targetGrams, Decimal.parse('120'));
      db.close();
    });
  });
}
