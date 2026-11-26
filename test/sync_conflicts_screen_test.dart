import 'dart:convert';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/core/ui_lang.dart';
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


  Future<PortfolioDb> seededWithAlertConflict(WidgetTester t) async {
    final db = await t.runAsync(seeded) as PortfolioDb;
    db.connection.execute(
      "INSERT INTO sync_conflicts (owner_id, tbl, row_id, kind, local_json, remote_json, at, seen) "
      "VALUES (?, 'alerts', 'a1', 'both-edited', ?, ?, '2026-11-22T00:00:00.000Z', 0)",
      [
        owner,
        jsonEncode({'id': 'a1', 'owner_id': owner, 'asset_code': 'GOLD_24', 'kind': 'threshold', 'direction': 'above', 'basis': 'buy', 'threshold_egp': '3000'}),
        jsonEncode({'id': 'a1', 'owner_id': owner, 'asset_code': 'GOLD_24', 'kind': 'changePct', 'direction': 'below', 'basis': 'sell', 'change_pct': '5'}),
      ],
    );
    return db;
  }

  Future<void> pumpTall(WidgetTester t, PortfolioDb db) async {
    await pump(t, db);
    // The extra card may sit below the fold: grow the viewport so lazy rows build.
    t.view.physicalSize = const Size(780, 4200);
    await t.pumpAndSettle();
  }

  testWidgets('enum codes in the conflict preview render as Arabic labels (kind/direction/basis)', (t) async {
    final db = await seededWithAlertConflict(t);
    await pumpTall(t, db);
    // Positives pinned to the value position of the rendered rows (نسختك:/السيرفر: prefixes).
    for (final w in ['نسختك: حد السعر', 'السيرفر: نسبة التغير', 'نسختك: يوصل فوق', 'السيرفر: ينزل تحت', 'نسختك: لو هتشتري', 'السيرفر: لو هتبيع كسر']) {
      expect(find.textContaining(w), findsWidgets, reason: 'Arabic label missing: $w');
    }
    // Exact raw-code negatives in the same value positions (no vacuous quote-wrapped patterns).
    for (final raw in ['نسختك: threshold', 'السيرفر: changePct', 'نسختك: above', 'السيرفر: below', 'نسختك: buy', 'السيرفر: sell', 'نسختك: raw']) {
      expect(find.textContaining(raw), findsNothing, reason: 'raw enum code leaked: $raw');
    }
    db.close();
  });

  testWidgets('enum codes in the conflict preview render as English labels (kind/direction/basis)', (t) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final db = await seededWithAlertConflict(t);
    await pumpTall(t, db);
    // Positives pinned to the value position of the rendered rows (Your version:/Server: prefixes).
    for (final w in ['Your version: Price limit', 'Server: Change %', 'Your version: Goes above', 'Server: Drops below', 'Your version: If you buy', 'Server: If you sell as scrap']) {
      expect(find.textContaining(w), findsWidgets, reason: 'English label missing: $w');
    }
    // Exact raw-code negatives in the same value positions (English test previously had none).
    for (final raw in ['Your version: threshold', 'Server: changePct', 'Your version: above', 'Server: below', 'Your version: buy', 'Server: sell', 'Your version: raw']) {
      expect(find.textContaining(raw), findsNothing, reason: 'raw enum code leaked: $raw');
    }
    expect(find.textContaining('يوصل فوق'), findsNothing);
    db.close();
  });

  testWidgets('English mode: conflict screen texts are English; user notes and the double-count warning keep their meaning', (t) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    final db = await t.runAsync(seeded) as PortfolioDb;
    await pump(t, db);
    final texts = t.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? w.textSpan?.toPlainText() ?? '').where((x) => x.isNotEmpty).toList();
    expect(find.textContaining('not counted twice'), findsOneWidget);
    expect(find.textContaining('not counted in the ledger or in realised profit'), findsOneWidget);
    final arabic = texts.where((x) => RegExp(r'[\u0600-\u06FF]').hasMatch(x)).toList();
    // Only user-entered notes (their own data) may stay Arabic.
    expect(arabic.where((x) => !x.contains('كيس الجوهري') && !x.contains('عدّلته')), isEmpty, reason: arabic.join(' | '));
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

  test('استرجاع نسخة المستخدم لا يكتب فوق تعديل أحدث على السيرفر: يرجع تعارضًا جديدًا ونسخة السيرفر تفضل', () async {
    final db = PortfolioDb.openAt(':memory:', ownerId: owner);
    AlertsDb.sharingConnection(db.connection, ownerId: owner);
    final remote = FakeRemote();
    SyncEngine eng() => SyncEngine(db: db.connection, ownerId: owner, remote: remote);
    db.upsert(bag('b1', '10'));
    await eng().sync();
    remote.serverEdit('bags', 'b1', {'weight_grams': '9'});
    db.upsert(bag('b1', '12'));
    await eng().sync();
    final c = SyncEngine.listConflicts(db.connection, owner).single;
    expect(SyncEngine.restoreLocalVersion(db.connection, owner, c.id), isTrue);
    // قبل ما المزامنة تشتغل، جهاز تاني يعدّل تاني على السيرفر
    remote.serverEdit('bags', 'b1', {'weight_grams': '20'});
    final r = await eng().sync();
    expect(r.ok, isTrue);
    expect(db.loadAll().single.weightGrams, Decimal.parse('20')); // السيرفر الأحدث كسب
    final all = SyncEngine.listConflicts(db.connection, owner);
    expect(all.length, 2); // الأصل القديم + تعارض جديد بنسخة المستخدم المسترجعة
    expect(all.any((x) => x.id != c.id && x.local!['weight_grams'] == '12'), isTrue);
    db.close();
  });

  test('عرض التعارض للعميل: أسماء أصول ومبالغ بوحدات بدل المعرّفات الخام', () {
    final fmt = MizanFormat(MizanNumerals.latn);
    final bags = {'b2': bag('b2', '8')};
    final c = SavedConflict(
      id: 1,
      table: 'sales',
      rowId: 's1',
      kind: 'sale-rolled-back',
      local: {'id': 's1', 'bag_id': 'b2', 'asset_code': 'GOLD_21', 'sold_grams': '5', 'gross_egp': '20000'},
      remote: null,
      at: DateTime.utc(2026, 11, 22),
      seen: false,
      resolution: null,
    );
    final text = conflictRows(c, bags: bags, format: fmt).map((r) => '${r.$1}=${r.$2}').join('|');
    expect(text, contains('ذهب عيار 21، 8 جم')); // الكيس
    expect(text, contains('5 جم'));
    expect(text, contains('20,000 ج'));
    expect(text, isNot(contains('GOLD_21')));
    expect(text, isNot(contains('b2')));
  });

  testWidgets('بيع متراجَع عنه: «شفتها بس» لا تحسمه، وتبقى علامة «مش محسوب في الدفتر»', (t) async {
    final db = await t.runAsync(seeded) as PortfolioDb;
    await pump(t, db);
    final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
    expect(find.byKey(Key('unresolved-label-${sale.id}')), findsOneWidget);
    await t.tap(find.byKey(Key('review-${sale.id}')));
    await t.pumpAndSettle();
    expect(find.byKey(Key('unresolved-label-${sale.id}')), findsOneWidget, reason: 'المراجعة لا تحسم');
    final after = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.id == sale.id);
    expect(after.seen, isTrue);
    expect(after.resolution, isNull);
    expect(find.text('اتسجّل في الدفتر'), findsNothing);
    db.close();
  });

  testWidgets('بيع متراجَع عنه: «سجّل البيع ده» يعرض بياناته الأصلية ورصيد الكيس، ويسجّله بتأكيد صريح', (t) async {
    final db = await t.runAsync(seeded) as PortfolioDb;
    await pump(t, db);
    final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
    await t.tap(find.byKey(Key('record-sale-${sale.id}')));
    await t.pumpAndSettle();
    expect(find.textContaining('رصيد الكيس دلوقتي 7 جم، وهيبقى 2 جم'), findsOneWidget);
    expect(find.textContaining('20,000'), findsWidgets);
    expect(find.textContaining('2026-11-22'), findsWidgets, reason: 'التاريخ الأصلي بلا إعادة إدخال');
    expect(db.loadSales(), isEmpty, reason: 'لا تسجيل قبل التأكيد');
    await t.tap(find.text('سجّله'));
    await t.pumpAndSettle();
    expect(db.loadSales().single.id, 's1');
    expect(db.loadAll().firstWhere((b) => b.id == 'b2').weightGrams, Decimal.parse('2'));
    expect(find.text('اتسجّل في الدفتر'), findsOneWidget);
    db.close();
  });

  testWidgets('بيع متراجَع عنه والرصيد لا يكفي: رسالة صريحة ولا تعديل ويبقى غير محسوم', (t) async {
    final db = await t.runAsync(seeded) as PortfolioDb;
    db.connection.execute("UPDATE bags SET weight_grams = '3' WHERE id = 'b2'");
    await pump(t, db);
    final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
    await t.tap(find.byKey(Key('record-sale-${sale.id}')));
    await t.pumpAndSettle();
    expect(find.textContaining('مايكفيش'), findsOneWidget);
    await t.tap(find.text('تمام'));
    await t.pumpAndSettle();
    expect(db.loadSales(), isEmpty);
    expect(find.byKey(Key('unresolved-label-${sale.id}')), findsOneWidget);
    db.close();
  });

  group('فشل الكتابة المحلية من شاشة التعارضات: رسالة صريحة، لا استثناء، لا نجاح كاذب', () {
    testWidgets('تسجيل البيع المتراجَع عنه يفشل: الدفتر والرصيد كما هما ويبقى غير محسوم', (t) async {
      final db = await t.runAsync(seeded) as PortfolioDb;
      await pump(t, db);
      final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
      db.connection.execute("CREATE TRIGGER fail_sale BEFORE INSERT ON sales BEGIN SELECT RAISE(ABORT, 'disk'); END");
      await t.tap(find.byKey(Key('record-sale-${sale.id}')));
      await t.pumpAndSettle();
      await t.tap(find.text('سجّله'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'لا استثناء غير ملتقَط');
      expect(find.textContaining('مقدرناش نكمّل'), findsOneWidget);
      expect(db.loadSales(), isEmpty);
      expect(db.loadAll().firstWhere((b) => b.id == 'b2').weightGrams, Decimal.parse('7'));
      expect(find.byKey(Key('unresolved-label-${sale.id}')), findsOneWidget);
      expect(find.text('اتسجّل في الدفتر'), findsNothing);
      db.close();
    });

    testWidgets('«شفتها بس» يفشل: رسالة صريحة وتبقى غير مراجَعة', (t) async {
      final db = await t.runAsync(seeded) as PortfolioDb;
      await pump(t, db);
      final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
      db.connection.execute("CREATE TRIGGER fail_rev BEFORE UPDATE ON sync_conflicts BEGIN SELECT RAISE(ABORT, 'disk'); END");
      await t.tap(find.byKey(Key('review-${sale.id}')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining('مقدرناش نكمّل'), findsOneWidget);
      expect(SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.id == sale.id).seen, isFalse);
      db.close();
    });

    testWidgets('«رجّع نسختي» يفشل: النسخة الحالية سليمة ورسالة صريحة', (t) async {
      final db = await t.runAsync(seeded) as PortfolioDb;
      await pump(t, db);
      final c = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'bags' && c.canRestore);
      final before = db.loadAll().firstWhere((b) => b.id == c.rowId).weightGrams;
      db.connection.execute("CREATE TRIGGER fail_rest BEFORE UPDATE ON bags BEGIN SELECT RAISE(ABORT, 'disk'); END");
      await t.tap(find.byKey(Key('restore-${c.id}')));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining('مقدرناش نكمّل'), findsOneWidget);
      expect(db.loadAll().firstWhere((b) => b.id == c.rowId).weightGrams, before);
      db.close();
    });

    testWidgets('«ده مكرر» يفشل: رسالة، ولا يُحسم', (t) async {
      final db = await t.runAsync(seeded) as PortfolioDb;
      await pump(t, db);
      final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
      db.connection.execute("CREATE TRIGGER fail_dup BEFORE UPDATE ON sync_conflicts BEGIN SELECT RAISE(ABORT, 'disk'); END");
      await t.tap(find.byKey(Key('declare-dup-${sale.id}')));
      await t.pumpAndSettle();
      await t.tap(find.text('أيوه، مكرر'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.textContaining('مقدرناش نكمّل'), findsOneWidget);
      expect(SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.id == sale.id).resolution, isNull);
      expect(find.byKey(Key('unresolved-label-${sale.id}')), findsOneWidget);
      db.close();
    });
  });

  group('x2 (خط ×2 على 360×640)', () {
    void x2(WidgetTester t) {
      t.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      t.view.physicalSize = const Size(720, 1280);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
    }

    Future<void> pumpX2(WidgetTester t, PortfolioDb db) async {
      x2(t);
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

    void expectInFrame(WidgetTester t, Finder f, String label) {
      final r = t.getRect(f);
      expect(r.top >= 0 && r.bottom <= 640 && r.left >= 0 && r.right <= 360, isTrue, reason: '$label داخل الإطار: $r');
    }

    testWidgets('حوار «مش هنقدر نسجّله» (رصيد لا يكفي) يُوصل إليه ويُغلق بلا overflow', (t) async {
      final db = await t.runAsync(seeded) as PortfolioDb;
      // بعد المزامنة رصيد b2 هو نسخة السيرفر 7؛ نرجّعه 3 (بيع 5 جم) ⇒ رصيد لا يكفي ⇒ حوار التعذّر
      db.connection.execute("UPDATE bags SET weight_grams = '3' WHERE id = 'b2'");
      await pumpX2(t, db);
      final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
      final btn = find.byKey(Key('record-sale-${sale.id}'));
      await t.ensureVisible(btn);
      await t.pumpAndSettle();
      await t.tap(btn);
      await t.pumpAndSettle();
      expect(find.text('مش هنقدر نسجّله دلوقتي'), findsOneWidget, reason: 'حوار التعذّر ظهر عند ×2');
      expectInFrame(t, find.text('تمام'), 'تمام');
      expect(t.takeException(), isNull);
      await t.tap(find.text('تمام'));
      await t.pumpAndSettle();
      expect(find.text('مش هنقدر نسجّله دلوقتي'), findsNothing, reason: '«تمام» أغلق الحوار');
      db.close();
    });

    testWidgets('حوار تأكيد تسجيل البيع يُوصل لزرّيه ويُغلق بـ«لأ، سيبها» بلا overflow', (t) async {
      // seeded كما هو: رصيد b2 بعد المزامنة 7 (نسخة السيرفر) ≥ بيع 5 جم ⇒ الفحص ok ⇒ حوار التأكيد
      final db = await t.runAsync(seeded) as PortfolioDb;
      await pumpX2(t, db);
      final sale = SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.table == 'sales');
      final btn = find.byKey(Key('record-sale-${sale.id}'));
      await t.ensureVisible(btn);
      await t.pumpAndSettle();
      await t.tap(btn);
      await t.pumpAndSettle();
      expect(find.text('تسجّل البيع ده؟'), findsOneWidget, reason: 'حوار التأكيد ظهر عند ×2');
      expectInFrame(t, find.text('لأ، سيبها'), 'لأ، سيبها');
      expectInFrame(t, find.text('سجّله'), 'سجّله');
      expect(t.takeException(), isNull);
      await t.tap(find.text('لأ، سيبها'));
      await t.pumpAndSettle();
      expect(find.text('تسجّل البيع ده؟'), findsNothing, reason: '«لأ، سيبها» أغلق الحوار');
      // لم يُسجَّل شيء: التعارض بلا حسم والدفتر بلا البيع
      expect(SyncEngine.listConflicts(db.connection, owner).firstWhere((c) => c.id == sale.id).resolution, isNull);
      expect(db.connection.select("SELECT 1 FROM sales WHERE id = 's1'"), isEmpty);
      db.close();
    });
  });
}
