import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:mizan/src/data/sync_providers.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_remote.dart';
import 'support/flutter_paths.dart';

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
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  const owner = 'u:dev-user';
  setUp(() async => _fonts());

  // جهاز واحد: بيع محلي لم يُرفع على كيس عدّله الخادم، فيُتراجع عنه ويُحفظ (تعارض حقيقي من المحرك).
  Future<PortfolioDb> withRolledBackSale() async {
    final db = PortfolioDb.openAt(':memory:', ownerId: owner);
    AlertsDb.sharingConnection(db.connection, ownerId: owner);
    final remote = FakeRemote();
    SyncEngine eng() => SyncEngine(db: db.connection, ownerId: owner, remote: remote);
    db.upsert(Bag(
      id: 'b2',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('8'),
      paidEgpPerGram: Decimal.parse('3000'),
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    await eng().sync();
    remote.serverEdit('bags', 'b2', {'weight_grams': '7'});
    db.applySale(
      Sale(
        id: 's1',
        bagId: 'b2',
        assetCode: 'GOLD_21',
        soldGrams: Decimal.parse('1'),
        grossEgp: Decimal.parse('3500'),
        costBasisEgp: Decimal.parse('3000'),
        realizedProfitEgp: Decimal.parse('500'),
        soldAt: DateTime.utc(2026, 11, 22),
      ),
      remainingGrams: Decimal.parse('7'),
    );
    await eng().sync();
    expect(SyncEngine.listConflicts(db.connection, owner).where((c) => c.isUnresolvedSale), hasLength(1));
    return db;
  }

  Future<ProviderContainer> pump(WidgetTester t, PortfolioDb db, {Widget body = const WalletHome()}) async {
    t.view.physicalSize = const Size(780, 1700);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    late ProviderContainer c;
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: Consumer(builder: (ctx, ref, _) {
        c = ProviderScope.containerOf(ctx);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: MizanTheme.dark(),
          locale: const Locale('ar'),
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          supportedLocales: const [Locale('ar')],
          home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: body)),
        );
      }),
    ));
    await t.pumpAndSettle();
    return c;
  }

  testWidgets('المحفظة تعرض تنبيه بيع غير محسوب، و«تمت المراجعة» لا تخفيه، وإعادة التسجيل تخفيه', (t) async {
    final db = await t.runAsync(withRolledBackSale) as PortfolioDb;
    final c = await pump(t, db);
    expect(find.byKey(const Key('unresolved-sales-banner')), findsOneWidget);
    expect(find.textContaining('اتشال من الدفتر'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/wallet_unresolved_sale.png'));

    final id = SyncEngine.listConflicts(db.connection, owner).firstWhere((x) => x.isUnresolvedSale).id;
    SyncEngine.markConflictReviewed(db.connection, owner, id);
    c.invalidate(conflictsProvider);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('unresolved-sales-banner')), findsOneWidget, reason: 'المراجعة وحدها لا تخفي التنبيه');

    SyncEngine.recordRolledBackSale(db.connection, owner, id);
    c.invalidate(conflictsProvider);
    c.invalidate(bagsProvider);
    c.invalidate(salesProvider);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('unresolved-sales-banner')), findsNothing);
    db.close();
  });

  testWidgets('قسم المبيعات وسطر الربح المحقق يحملان تنبيه البيع غير المحسوب', (t) async {
    final db = await t.runAsync(withRolledBackSale) as PortfolioDb;
    // بيع محلي عادي مسجّل بجانب البيع المتراجَع عنه (لا دمج ولا حذف لأي منهما).
    db.applySale(
      Sale(
        id: 's2',
        bagId: 'b2',
        assetCode: 'GOLD_21',
        soldGrams: Decimal.parse('1'),
        grossEgp: Decimal.parse('3500'),
        costBasisEgp: Decimal.parse('3000'),
        realizedProfitEgp: Decimal.parse('500'),
        soldAt: DateTime.utc(2026, 11, 23),
      ),
      remainingGrams: Decimal.parse('6'),
    );
    final c = await pump(t, db);
    c.invalidate(bagsProvider);
    c.invalidate(salesProvider);
    await t.pumpAndSettle();
    expect(find.textContaining('مش شامل 1 بيع'), findsOneWidget);
    await t.ensureVisible(find.textContaining('عمليات البيع'));
    await t.tap(find.textContaining('عمليات البيع'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('sales-unresolved-note')), findsOneWidget);
    // البيعان متمايزان: القائمة تعرض البيع المسجّل فقط وتذكر أن غيره خارج الدفتر.
    expect(find.textContaining('مش شاملة 1 بيع'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/wallet_sales_unresolved_note.png'));
    db.close();
  });

  testWidgets('بلا تعارضات: لا تنبيه', (t) async {
    final db = PortfolioDb.openAt(':memory:', ownerId: owner);
    AlertsDb.sharingConnection(db.connection, ownerId: owner);
    await pump(t, db);
    expect(find.byKey(const Key('unresolved-sales-banner')), findsNothing);
    db.close();
  });

  testWidgets('الرئيسية: بطاقة المحفظة تحذّر من بيع غير محسوب (نص + دلالة)، وتختفي بعد الحسم', (t) async {
    final db = await t.runAsync(withRolledBackSale) as PortfolioDb;
    final h = t.ensureSemantics();
    final c = await pump(t, db, body: const HomeScreen());
    expect(find.textContaining('فيه بيع مش محسوب في الدفتر'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^محفظتك')), findsOneWidget);
    final sem = t.getSemantics(find.bySemanticsLabel(RegExp('^محفظتك')));
    expect(sem.hint, contains('مش محسوبة في الدفتر'));
    expect(find.textContaining('ناقصة'), findsNothing, reason: 'لا نخمّن اتجاه الخطأ');
    expect(find.textContaining('مش دقيقة'), findsOneWidget);
    await expectLater(find.byType(HomeScreen), matchesGoldenFile('goldens/home_unresolved_sale.png'));
    final id = SyncEngine.listConflicts(db.connection, owner).firstWhere((x) => x.isUnresolvedSale).id;
    SyncEngine.markConflictReviewed(db.connection, owner, id);
    c.invalidate(conflictsProvider);
    await t.pumpAndSettle();
    expect(find.textContaining('فيه بيع مش محسوب في الدفتر'), findsOneWidget, reason: 'المراجعة وحدها لا تخفيه');
    SyncEngine.declareSaleDuplicate(db.connection, owner, id);
    c.invalidate(conflictsProvider);
    await t.pumpAndSettle();
    expect(find.textContaining('فيه بيع مش محسوب في الدفتر'), findsNothing);
    h.dispose();
  });
}
