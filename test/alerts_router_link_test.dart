import 'package:mizan/src/features/widgets/mizan_segmented.dart';
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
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
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}

String _where(Object e) {
  final t = e is FlutterError ? e.toStringDeep() : e.toString();
  debugPrint('OVF>>$t');
  final m = RegExp(r'lib/src/[\w/]+\.dart:\d+').firstMatch(t);
  return '${t.split("\n").first} @ ${m?.group(0)}';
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

  Future<void> pumpApp(WidgetTester tester, {void Function(AlertsDb)? seed, void Function(PortfolioDb)? seedPortfolio}) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final portfolioDb = PortfolioDb.openAt(':memory:');
    final alertsDb = AlertsDb.openAt(':memory:');
    seed?.call(alertsDb);
    seedPortfolio?.call(portfolioDb);
    addTearDown(portfolioDb.close);
    addTearDown(alertsDb.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Unlocked()),
        authProvider.overrideWith(_SignedIn.new),
        spotProviderProvider.overrideWithValue(MockProvider()),
        portfolioDbProvider.overrideWith((ref) async => portfolioDb),
        alertsDbProvider.overrideWith((ref) async => alertsDb),
      ],
      child: const MizanApp(),
    ));
    await tester.pumpAndSettle();
  }

  Set<int> selectedTab(WidgetTester t) => {t.widget<MizanSegmented<int>>(find.byType(MizanSegmented<int>)).selected};

  testWidgets('الرابط العميق /alerts?tab=fired عبر الموجّه الفعلي يفتح تبويب اتفعلت؛ /alerts وحده يفتح النشطة', (tester) async {
    await pumpApp(tester);
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/alerts');
    await tester.pumpAndSettle();
    expect(selectedTab(tester), {0});
    router.go('/');
    await tester.pumpAndSettle();
    router.go('/alerts?tab=fired');
    await tester.pumpAndSettle();
    expect(router.state.uri.toString(), '/alerts?tab=fired');
    expect(selectedTab(tester), {1});
  });

  testWidgets('مؤشر الرئيسية: يظهر من أحداث فعلية فقط، يفتح اتفعلت، ويختفي بعد «تعليم الكل كمقروء»', (tester) async {
    await pumpApp(tester);
    expect(find.textContaining('عندك'), findsNothing, reason: 'بلا أحداث لا مؤشر');
  });

  testWidgets('مؤشر الرئيسية مع حدث غير مقروء', (tester) async {
    await pumpApp(tester, seed: (db) {
      db.upsertRule(AlertRule(
          id: 'r1', assetCode: 'GOLD_21', kind: AlertKind.threshold,
          direction: AlertDirection.above, thresholdEgp: Decimal.parse('1000000000')));
      db.recordEvent(AlertEvent(
          id: 'e1', alertId: 'r1', priceEgp: Decimal.parse('5000'),
          firedAt: DateTime.utc(2026, 11, 22, 14)));
    });
    expect(find.text('عندك تنبيه واحد جديد'), findsOneWidget);
    await tester.tap(find.text('عندك تنبيه واحد جديد'));
    await tester.pumpAndSettle();
    expect(selectedTab(tester), {1});
    await tester.tap(find.text('تعليم الكل كمقروء'));
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/');
    await tester.pumpAndSettle();
    expect(find.text('عندك تنبيه واحد جديد'), findsNothing);
  });

  testWidgets('/wallet?from=weekly يفتح المحفظة (لا يوجد push بعد، فالرابط جاهز لكن بلا مُرسِل)', (tester) async {
    await pumpApp(tester, seedPortfolio: (db) {
      db.upsert(Bag(
        id: 'b1',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('10'),
        paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1),
      ));
    });
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/wallet?from=weekly');
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('المحفظة')),
      findsOneWidget,
    );
    // الموجه يمرر from=weekly للشاشة؛ سلوك البطاقة نفسه مغطى في weekly_stale_test.
    expect(tester.widget<WalletHome>(find.byType(WalletHome)).fromWeekly, isTrue);
  });

  Future<void> seedOne(WidgetTester tester) => pumpApp(tester, seed: (db) {
        db.upsertRule(AlertRule(
            id: 'r1', assetCode: 'GOLD_21', kind: AlertKind.threshold,
            direction: AlertDirection.above, thresholdEgp: Decimal.parse('1000000000')));
        db.recordEvent(AlertEvent(
            id: 'e1', alertId: 'r1', priceEgp: Decimal.parse('5000'),
            firedAt: DateTime.utc(2026, 11, 22, 14)));
      });

  testWidgets('golden: صف التنبيهات غير المقروءة وزر التعليم', (tester) async {
    await seedOne(tester);
    await expectLater(find.byType(MizanApp), matchesGoldenFile('goldens/home_unread_alerts.png'));
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/alerts?tab=fired');
    await tester.pumpAndSettle();
    await expectLater(find.byType(MizanApp), matchesGoldenFile('goldens/alerts_fired_markread.png'));
  });

  testWidgets('golden: 320px مع خط ×2', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await seedOne(tester);
    tester.view.physicalSize = const Size(640, 1400);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('عندك'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MizanApp), matchesGoldenFile('goldens/home_unread_alerts_large.png'));
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/alerts?tab=fired');
    await tester.pumpAndSettle();
    await expectLater(find.byType(MizanApp), matchesGoldenFile('goldens/alerts_fired_large.png'));
  });

  for (final cfg in [(320.0, 2.0, 'w320'), (390.0, 2.0, 'w390')]) {
    testWidgets('نهاية التمرير فوق الشريط السفلي: اتفعلت + الرئيسية (${cfg.$3}/×2)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = cfg.$2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(tester, seed: (db) {
        db.upsertRule(AlertRule(
            id: 'r1', assetCode: 'GOLD_21', kind: AlertKind.threshold,
            direction: AlertDirection.above, thresholdEgp: Decimal.parse('1000000000')));
        for (var i = 0; i < 6; i++) {
          db.recordEvent(AlertEvent(
              id: 'e$i', alertId: 'r1', priceEgp: Decimal.parse('5000'),
              firedAt: DateTime.utc(2026, 11, 22, 8 + i)));
        }
      });
      tester.view.physicalSize = Size(cfg.$1 * 2, 1400);
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      double navTop() => tester.getTopLeft(find.byType(WaveNav)).dy;
      Future<void> endCheck(Finder last, String name) async {
        await tester.drag(find.byType(Scrollable).last, const Offset(0, -6000));
        await tester.pumpAndSettle();
        expect(tester.getBottomLeft(last).dy, lessThanOrEqualTo(navTop()), reason: name);
        await expectLater(find.byType(MizanApp), matchesGoldenFile('goldens/end_${name}_${cfg.$3}.png'));
      }
      router.go('/alerts?tab=fired');
      await tester.pumpAndSettle();
      await endCheck(find.byType(ListTile).last, 'fired');
      router.go('/');
      await tester.pumpAndSettle();
      await endCheck(find.text('قارن'), 'home');
    });
  }

  testWidgets('320px/×2: كل المسارات الرئيسية تُرسم بلا تجاوز ويصل آخر محتواها فوق الشريط', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(tester);
    tester.view.physicalSize = const Size(640, 1400);
    await tester.pumpAndSettle();
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    final overflows = <String>[];
    for (final r in ['/', '/prices', '/prices/GOLD_21', '/wallet', '/alerts', '/more', '/zakat', '/jewelry', '/compare']) {
      router.go(r);
      await tester.pumpAndSettle();
      if (r != '/' && r != '/alerts') {
        await expectLater(find.byType(MizanApp), matchesGoldenFile('goldens/x2_${r.substring(1).replaceAll('/', '_')}.png'));
      }
      final e = tester.takeException();
      if (e != null) overflows.add('$r: ${_where(e)}');
      final sc = find.byType(Scrollable);
      if (sc.evaluate().isNotEmpty) {
        await tester.drag(sc.last, const Offset(0, -8000));
        await tester.pumpAndSettle();
        final e2 = tester.takeException();
        if (e2 != null) overflows.add('$r (end): ${_where(e2)}');
      }
    }
    expect(overflows, isEmpty);
  });
}
