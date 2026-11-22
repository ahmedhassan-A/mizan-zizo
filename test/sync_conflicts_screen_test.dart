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
import 'package:mizan/src/data/sync_engine.dart';
import 'package:mizan/src/features/more/sync_conflicts_screen.dart';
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

Bag bag(String id, String grams, {String note = ''}) => Bag(
      id: id,
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse(grams),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.parse('500'),
      boughtAt: DateTime.utc(2026, 10, 1),
      note: note,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  const owner = 'u:dev-user';
  setUp(() async => _fonts());

  /// تعارضان حقيقيان من المحرك: تعديل مزدوج على كيس، وبيع تم التراجع عنه.
  Future<PortfolioDb> seeded() async {
    final db = PortfolioDb.openAt(':memory:', ownerId: owner);
    AlertsDb.sharingConnection(db.connection, ownerId: owner);
    final remote = FakeRemote();
    SyncEngine eng() => SyncEngine(db: db.connection, ownerId: owner, remote: remote);
    db.upsert(bag('b1', '10', note: 'كيس الجوهري'));
    db.upsert(bag('b2', '8'));
    await eng().sync();
    remote.serverEdit('bags', 'b1', {'weight_grams': '9', 'note': 'عدّلته من التابلت'});
    db.upsert(bag('b1', '12', note: 'عدّلته من التليفون'));
    remote.serverEdit('bags', 'b2', {'weight_grams': '7'});
    db.upsert(bag('b2', '3'));
    db.connection.execute(
      "INSERT INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at) "
      "VALUES ('s1', ?, 'b2', 'GOLD_21', '5', '20000', '0', '15000', '5000', '2026-11-22T00:00:00.000Z')",
      [owner],
    );
    final r = await eng().sync();
    expect(r.ok, isTrue);
    expect(r.conflicts, 3);
    return db;
  }

  Future<void> pump(WidgetTester t, PortfolioDb db) async {
    t.view.physicalSize = const Size(780, 2600);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: SyncConflictsScreen()),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('شاشة التعارضات: تعرض النسختين، وتسجيل المراجعة لا يمسح الأصل', (t) async {
    final db = await t.runAsync(seeded) as PortfolioDb;
    await pump(t, db);
    expect(find.text('تعارضات المزامنة'), findsOneWidget);
    expect(find.textContaining('نسختك: 12'), findsOneWidget);
    expect(find.textContaining('السيرفر: 9'), findsOneWidget);
    expect(find.textContaining('شلنا البيع من عندك'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sync_conflicts.png'));
    final firstReview = find.textContaining('تمام، راجعتها').first;
    await t.tap(firstReview);
    await t.pumpAndSettle();
    expect(find.text('تمت المراجعة'), findsOneWidget);
    expect(db.connection.select('SELECT COUNT(*) c FROM sync_conflicts').first['c'], 3); // لا شيء اتمسح
    db.close();
  });

  test('استرجاع نسخة المستخدم: تعديل عادي يُرفع لاحقًا، والبيع المتراجَع عنه لا يعود وحده', () async {
    final db = await seeded();
    final list = SyncEngine.listConflicts(db.connection, owner);
    final both = list.firstWhere((c) => c.table == 'bags' && c.rowId == 'b1');
    final sale = list.firstWhere((c) => c.table == 'sales');
    expect(sale.canRestore, isFalse);
    expect(SyncEngine.restoreLocalVersion(db.connection, owner, sale.id), isFalse);
    expect(db.connection.select('SELECT COUNT(*) c FROM sales').first['c'], 0);
    expect(db.loadAll().firstWhere((b) => b.id == 'b1').weightGrams, Decimal.parse('9'));
    expect(both.canRestore, isTrue);
    expect(SyncEngine.restoreLocalVersion(db.connection, owner, both.id), isTrue);
    expect(db.loadAll().firstWhere((b) => b.id == 'b1').weightGrams, Decimal.parse('12'));
    expect(SyncEngine.unseenConflicts(db.connection, owner), 2);
    // الأصل محفوظ بعد الاسترجاع
    expect(SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.id == both.id).local!['weight_grams'], '12');
    db.close();
  });
}
