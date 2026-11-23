import 'flutter_test_config.dart' show kTestNow;
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/clock.dart';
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('weekly card: fresh prices show the change; delayed prices say so and show no percentage',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'settings.weeklySummary': true});
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    db.recordSnapshot(Decimal.parse('190000'), now: kTestNow.subtract(const Duration(days: 8)));
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    addTearDown(() => mizanClock = () => kTestNow);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: WalletHome())),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('فرق عن لقطة قديمة'), findsOneWidget);
    expect(find.textContaining('الأسعار متأخرة'), findsNothing);

    // ساعة الجهاز تتقدم 3 ساعات: الأسعار «متأخرة» محليًا، بلا أي طلب شبكة.
    mizanClock = () => kTestNow.add(const Duration(hours: 3));
    ProviderScope.containerOf(tester.element(find.byType(WalletHome))).read(freshnessClockProvider.notifier).touch();
    await tester.pumpAndSettle();
    expect(find.textContaining('الأسعار متأخرة'), findsOneWidget);
    expect(find.textContaining('فرق عن لقطة قديمة'), findsNothing);
    expect(find.textContaining('%)'), findsNothing);
  });

  Future<PortfolioDb> seed() async {
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
        id: 'b1',
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('50'),
        paidEgpPerGram: Decimal.parse('3000'),
        boughtAt: DateTime.utc(2026, 10, 1)));
    db.recordSnapshot(Decimal.parse('190000'), now: kTestNow.subtract(const Duration(days: 8)));
    return db;
  }

  Future<void> pumpWallet(WidgetTester tester, PortfolioDb db, {bool fromWeekly = false}) async {
    tester.view.physicalSize = const Size(780, 2200);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(
            textDirection: TextDirection.rtl, child: Scaffold(body: WalletHome(fromWeekly: fromWeekly))),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('from=weekly: يتجاوز إخفاء الأسبوع للزيارة فقط، بلا مسح سجل الإخفاء', (tester) async {
    String weekKey(DateTime d) {
      final thursday = d.toUtc().add(Duration(days: 3 - ((d.toUtc().weekday + 6) % 7)));
      final firstThursday = DateTime.utc(thursday.year);
      final week = 1 + (thursday.difference(firstThursday).inDays ~/ 7);
      return '${thursday.year}-W$week';
    }

    final key = weekKey(DateTime.now());
    SharedPreferences.setMockInitialValues(<String, Object>{
      'settings.weeklySummary': true,
      'weekly_summary_dismissed_week': key,
    });
    await pumpWallet(tester, await seed());
    expect(find.text('ملخص أسبوعك'), findsNothing, reason: 'مخفي هذا الأسبوع');
    await pumpWallet(tester, await seed(), fromWeekly: true);
    expect(find.text('ملخص أسبوعك'), findsOneWidget, reason: 'وصول من الإشعار يظهره');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('weekly_summary_dismissed_week'), key, reason: 'سجل الإخفاء لم يُمس');
  });

  testWidgets('from=weekly: لا يتجاوز مفتاح الملخص المعطل من الإعدادات', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pumpWallet(tester, await seed(), fromWeekly: true);
    expect(find.text('ملخص أسبوعك'), findsNothing);
  });

  testWidgets('close button hides the card this week and the choice persists (switch stays on)', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'settings.weeklySummary': true});
    await pumpWallet(tester, await seed());
    expect(find.text('ملخص أسبوعك'), findsOneWidget);
    await tester.tap(find.byTooltip('اخفِ ملخص الأسبوع'));
    await tester.pumpAndSettle();
    expect(find.text('ملخص أسبوعك'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('weekly_summary_dismissed_week'), isNotNull);
    expect(prefs.getBool('settings.weeklySummary'), isTrue);
  });

  testWidgets('one-tap off from the card turns the setting off and persists it', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'settings.weeklySummary': true});
    await pumpWallet(tester, await seed());
    await tester.tap(find.text('وقّف الملخص الأسبوعي'));
    await tester.pumpAndSettle();
    expect(find.text('ملخص أسبوعك'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('settings.weeklySummary'), isFalse);
  });

  testWidgets('switch off by default: no card even with an old snapshot', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pumpWallet(tester, await seed());
    expect(find.text('ملخص أسبوعك'), findsNothing);
  });
}
