import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/sync_providers.dart';
import 'package:mizan/src/features/more/account_panel.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_remote.dart';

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



class _Gw implements AuthGateway {
  @override
  AuthIdentity? get current => const AuthIdentity(userId: 'u', email: 'dev@mizan.app');
  @override
  Stream<AuthIdentity?> get changes => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) async => throw UnimplementedError();
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String p) async => throw UnimplementedError();
}


Bag _bag(String id, String note) => Bag(
    id: id,
    assetCode: 'GOLD_21',
    weightGrams: Decimal.parse('5'),
    paidEgpPerGram: Decimal.parse('3000'),
    makingPaidEgp: Decimal.parse('0'),
    boughtAt: DateTime.utc(2026, 10, 1),
    note: note);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  Future<(FakeRemote, PortfolioDb)> boot(WidgetTester t, double scale) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final remote = FakeRemote();
    late PortfolioDb db;
    await t.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        authGatewayProvider.overrideWithValue(_Gw()),
        remoteStoreProvider.overrideWithValue(remote),
        portfolioDbProvider.overrideWith((ref) async {
          db = PortfolioDb.openAt(':memory:', ownerId: ref.watch(currentOwnerProvider));
          ref.onDispose(db.close);
          return db;
        }),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: Directionality(
            textDirection: TextDirection.rtl, child: Scaffold(body: SingleChildScrollView(child: const AccountPanel()))),
      ),
    ));
    await t.pumpAndSettle();
    await t.runAsync(() => ProviderScope.containerOf(t.element(find.byType(AccountPanel))).read(portfolioDbProvider.future));
    return (remote, db);
  }

  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    testWidgets('عنصر معزول: الرسالة ظاهرة فعلًا في شاشة الحساب، ثم تختفي بعد تعديله ومزامنة تالية ($tag)', (t) async {
      final (remote, db) = await boot(t, s);
      db.upsert(_bag('huge-bag-1', 'y' * 100000));
      db.upsert(_bag('fine', 'ok'));
      await t.tap(find.text('زامن دلوقتي'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pumpAndSettle();
      expect(find.textContaining('ما اترفعش لأن حجمه أكبر من حد المزامنة'), findsOneWidget);
      expect(find.textContaining('قطعة ومبيعاتها (huge-b…)'), findsOneWidget);
      expect(find.textContaining('مش هيتحل بإعادة المحاولة'), findsOneWidget);
      expect(find.textContaining('احذف'), findsNothing);
      expect(remote.data['bags']!.keys, ['fine'], reason: 'غير الكبير اترفع، والكبير لا');
      expect(db.connection.select("SELECT 1 FROM bags WHERE id='huge-bag-1'"), isNotEmpty, reason: 'باقي محليًّا');
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/sync_held_$tag.png'));

      // تعديله ليصير ضمن الحد، ثم مزامنة تالية
      db.upsert(_bag('huge-bag-1', 'short'));
      await t.tap(find.text('زامن دلوقتي'));
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await t.pumpAndSettle();
      expect(find.textContaining('ما اترفعش'), findsNothing);
      expect(remote.data['bags']!.keys.toSet(), {'fine', 'huge-bag-1'});
    });
  }
}
