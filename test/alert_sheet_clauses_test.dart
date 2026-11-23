import 'flutter_test_config.dart' show kTestNow;
import 'package:flutter_riverpod/misc.dart' show Override;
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
import 'package:mizan/src/data/pricing_service.dart';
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

  Future<AlertsDb> pump(WidgetTester t, List<Override> o) async {
    t.view.physicalSize = const Size(780, 2400);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        spotProviderProvider.overrideWithValue(MockProvider()),
        alertsDbProvider.overrideWith((ref) async => db),
        ...o,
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
    return db;
  }

  Future<void> openSheet(WidgetTester t) async {
    await t.tap(find.text('تنبيه جديد'));
    await t.pumpAndSettle();
  }

  testWidgets('7.5: النموذج يعرض «السعر دلوقتي»، ويحفظ التهدئة المختارة، ويرفض المكرر بالرسالة الودية', (t) async {
    final db = await pump(t, const []);
    await openSheet(t);
    expect(find.textContaining('السعر دلوقتي'), findsOneWidget);
    await t.enterText(find.byType(TextFormField).first, '9000');
    await t.tap(find.text('خيارات متقدمة'));
    await t.pumpAndSettle();
    await t.tap(find.text('15د'));
    await t.pumpAndSettle();
    await t.tap(find.text('احفظ التنبيه'));
    await t.pumpAndSettle();
    final rules = db.loadRules();
    expect(rules, hasLength(1));
    expect(rules.single.cooldownMin, 15);
    expect(rules.single.basis, AlertBasis.raw);
    // نفس التنبيه مرة ثانية: لا حفظ ورسالة ودية.
    await openSheet(t);
    await t.enterText(find.byType(TextFormField).first, '9000');
    await t.tap(find.text('خيارات متقدمة'));
    await t.pumpAndSettle();
    await t.tap(find.text('15د'));
    await t.pumpAndSettle();
    await t.tap(find.text('احفظ التنبيه'));
    await t.pumpAndSettle();
    expect(find.text('عندك تنبيه زيه شغال بالفعل'), findsOneWidget);
    expect(db.loadRules(), hasLength(1));
  });

  testWidgets('7.5: على أسعار قديمة الحفظ مرفوض برسالة «الأسعار واقفة» ولا يُنشأ تنبيه', (t) async {
    final db = await pump(t, [
      freshBoardProvider.overrideWith((ref) {
        final far = kTestNow.add(const Duration(days: 30));
        return ref.watch(priceBoardProvider).whenData((b) => b.withAgeAt(far));
      }),
    ]);
    await openSheet(t);
    await t.enterText(find.byType(TextFormField).first, '9000');
    await t.tap(find.text('احفظ التنبيه'));
    await t.pumpAndSettle();
    expect(find.text('الأسعار واقفة دلوقتي، جرب بعد شوية'), findsOneWidget);
    expect(db.loadRules(), isEmpty);
  });

  testWidgets('7.5: مفتاح التفعيل يعطّل التنبيه ويحفظ الحالة (محلي، بلا شبكة فلا تراجع تفاؤلي)', (t) async {
    final db = await pump(t, const []);
    db.upsertRule(AlertRule(
      id: 'r1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('5000'),
    ));
    final c = ProviderScope.containerOf(t.element(find.byType(AlertsHome)));
    c.invalidate(alertRulesProvider);
    await t.pumpAndSettle();
    expect(db.loadRules().single.active, isTrue);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(db.loadRules().single.active, isFalse);
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(db.loadRules().single.active, isTrue);
  });

  testWidgets('7.5: فشل كتابة المفتاح محليًا: رسالة، بلا استثناء غير ممسوك، والمفتاح يبقى على الحالة المحفوظة', (t) async {
    final db = await pump(t, const []);
    db.upsertRule(AlertRule(
      id: 'r1',
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse('5000'),
    ));
    final c = ProviderScope.containerOf(t.element(find.byType(AlertsHome)));
    c.invalidate(alertRulesProvider);
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.byType(Switch)).value, isTrue);
    db.close(); // يحاكي فشل التخزين المحلي: كل كتابة بعدها ترمي.
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    expect(find.text('مقدرناش نحفظ التغيير، حاول تاني'), findsOneWidget);
    expect(t.widget<Switch>(find.byType(Switch)).value, isTrue, reason: 'لم يُحفظ شيء فلا تظهر حالة جديدة');
    expect(t.takeException(), isNull);
  });

  AlertRule rule1() => AlertRule(
        id: 'r1',
        assetCode: 'GOLD_21',
        kind: AlertKind.threshold,
        direction: AlertDirection.above,
        thresholdEgp: Decimal.parse('5000'),
      );

  testWidgets('فشل إنشاء تنبيه: رسالة داخل الورقة، لا إغلاق، المدخلات باقية، الزر يعود، ثم نجاح بعد زوال العطل', (t) async {
    final db = await pump(t, const []);
    db.connection.execute("CREATE TRIGGER fail_ins BEFORE INSERT ON alerts BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await openSheet(t);
    await t.enterText(find.byType(TextFormField).first, '9000');
    await t.tap(find.text('احفظ التنبيه'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('save-error')), findsOneWidget);
    expect(db.loadRules(), isEmpty);
    expect(find.text('9000'), findsOneWidget, reason: 'المدخلات لم تضِع');
    expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'احفظ التنبيه')).onPressed, isNotNull);
    expect(t.takeException(), isNull);
    db.connection.execute('DROP TRIGGER fail_ins');
    await t.tap(find.text('احفظ التنبيه'));
    await t.pumpAndSettle();
    expect(db.loadRules(), hasLength(1));
  });

  testWidgets('فشل حذف تنبيه: رسالة، التنبيه باقٍ؛ وفشل «تراجع» بعد حذف ناجح: رسالة بلا استثناء', (t) async {
    final db = await pump(t, const []);
    db.upsertRule(rule1());
    final c = ProviderScope.containerOf(t.element(find.byType(AlertsHome)));
    c.invalidate(alertRulesProvider);
    await t.pumpAndSettle();
    db.connection.execute("CREATE TRIGGER fail_del BEFORE DELETE ON alerts BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await t.tap(find.byIcon(Icons.delete_outline));
    await t.pumpAndSettle();
    expect(find.textContaining('مقدرناش نمسح التنبيه'), findsOneWidget);
    expect(db.loadRules().map((r) => r.id), ['r1']);
    expect(t.takeException(), isNull);
    db.connection.execute('DROP TRIGGER fail_del');
    await t.pumpAndSettle(const Duration(seconds: 7));
    await t.tap(find.byIcon(Icons.delete_outline));
    await t.pumpAndSettle();
    expect(db.loadRules(), isEmpty);
    db.connection.execute("CREATE TRIGGER fail_ins2 BEFORE INSERT ON alerts BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await t.tap(find.text('تراجع'));
    await t.pumpAndSettle();
    expect(find.textContaining('مقدرناش نرجّع التنبيه'), findsOneWidget);
    expect(db.loadRules(), isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('فشل حفظ تعديل الحد: رسالة، الحد القديم باقٍ ومحفوظ، بلا استثناء', (t) async {
    final db = await pump(t, const []);
    db.upsertRule(rule1());
    final c = ProviderScope.containerOf(t.element(find.byType(AlertsHome)));
    c.invalidate(alertRulesProvider);
    await t.pumpAndSettle();
    db.connection.execute("CREATE TRIGGER f_ins BEFORE INSERT ON alerts BEGIN SELECT RAISE(ABORT, 'disk'); END");
    db.connection.execute("CREATE TRIGGER f_upd BEFORE UPDATE ON alerts BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await t.longPress(find.textContaining('لما يوصل'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), '6000');
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('save-error')), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget, reason: 'الحوار مفتوح');
    expect(find.text('6000'), findsOneWidget, reason: 'القيمة المكتوبة محفوظة في الحقل');
    expect(db.loadRules().single.thresholdEgp, Decimal.parse('5000'));
    expect(t.takeException(), isNull);
    db.connection.execute('DROP TRIGGER f_ins');
    db.connection.execute('DROP TRIGGER f_upd');
    await t.tap(find.text('حفظ'));
    await t.pumpAndSettle();
    expect(find.byType(TextFormField), findsNothing, reason: 'الحوار يُقفل بعد نجاح إعادة المحاولة');
    expect(db.loadRules().single.thresholdEgp, Decimal.parse('6000'));
  });
}
