import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:riverpod/misc.dart' show Override;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:decimal/decimal.dart';
import 'package:mizan/src/features/auth/reset_password_screen.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/sync_providers.dart';
import 'package:mizan/src/features/auth/forgot_screen.dart';
import 'package:mizan/src/features/more/account_panel.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/fake_remote.dart';

class _Gw implements AuthGateway {
  _Gw(this._cur);
  AuthIdentity? _cur;
  final _c = StreamController<AuthIdentity?>.broadcast();
  final resets = <String>[];
  bool failReset = false;
  @override
  AuthIdentity? get current => _cur;
  @override
  Stream<AuthIdentity?> get changes => _c.stream;
  @override
  Future<AuthIdentity> signIn(String e, String p) async => throw UnimplementedError();
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {
    _cur = null;
    _c.add(null);
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    if (failReset) throw const AuthFailure('x');
    resets.add(email);
  }

  String? newPasswordSet;
  final recovery = StreamController<void>.broadcast();
  @override
  Stream<void> get passwordRecovery => recovery.stream;
  @override
  Future<AuthIdentity> updatePassword(String newPassword) async {
    if (newPassword.length < 8) throw const AuthFailure('weak', code: 'weak_password');
    newPasswordSet = newPassword;
    return AuthIdentity(userId: 'uid-1', email: 'a@example.invalid');
  }
}

Widget _host(Widget child, List<Override> overrides) => ProviderScope(
      key: UniqueKey(),
      overrides: overrides,
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
      ),
    );

void main() {
  test('المزامنة: ترفض الضيف، وتزامن المالك المسجَّل وتحدّث البيانات المحلية', () async {
    final gw = _Gw(const AuthIdentity(userId: 'uid-1', email: 'a@example.invalid'));
    final remote = FakeRemote();
    final dbs = <PortfolioDb>[];
    final c = ProviderContainer(overrides: [
      authGatewayProvider.overrideWithValue(gw),
      remoteStoreProvider.overrideWithValue(remote),
      portfolioDbProvider.overrideWith((ref) async {
        final db = PortfolioDb.openAt(':memory:', ownerId: ref.watch(currentOwnerProvider));
        dbs.add(db);
        return db;
      }),
    ]);
    addTearDown(c.dispose);
    final db = await c.read(portfolioDbProvider.future);
    db.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('10'),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.zero,
      boughtAt: DateTime.utc(2026, 10, 1),
    ));
    await c.read(syncProvider.notifier).syncNow();
    expect(c.read(syncProvider).phase, SyncPhase.done);
    expect(remote.data['bags']!.keys, ['b1']);

    // فشل شبكة: حالة فشل صادقة والبيانات المحلية سليمة
    remote.failPull = true;
    await c.read(syncProvider.notifier).syncNow();
    expect(c.read(syncProvider).phase, SyncPhase.failed);
    expect(c.read(syncProvider).lastOkAt, isNotNull);
    expect(db.loadAll().length, 1);

    // ضيف: لا طلبات
    final guest = ProviderContainer(overrides: [remoteStoreProvider.overrideWithValue(remote)]);
    addTearDown(guest.dispose);
    remote.failPull = false;
    final before = remote.pushes;
    await guest.read(syncProvider.notifier).syncNow();
    expect(guest.read(syncProvider).phase, SyncPhase.idle);
    expect(remote.pushes, before);
  });

  testWidgets('لوحة الحساب: الضيف يرى الدخول فقط، والمسجَّل يرى المزامنة والخروج وينفذ الخروج بعد تأكيد', (t) async {
    final guestGw = _Gw(null);
    await t.pumpWidget(_host(const AccountPanel(), [authGatewayProvider.overrideWithValue(guestGw)]));
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('زامن دلوقتي'), findsNothing);

    final gw = _Gw(const AuthIdentity(userId: 'uid-1', email: 'a@example.invalid'));
    await t.pumpWidget(_host(const AccountPanel(), [
      authGatewayProvider.overrideWithValue(gw),
      remoteStoreProvider.overrideWithValue(FakeRemote()),
    ]));
    expect(find.text('a@example.invalid'), findsOneWidget);
    expect(find.text('زامن دلوقتي'), findsOneWidget);
    await t.tap(find.text('تسجيل الخروج'));
    await t.pumpAndSettle();
    expect(find.text('اخرج'), findsOneWidget);
    await t.tap(find.text('إلغاء'));
    await t.pumpAndSettle();
    expect(gw.current, isNotNull);
    await t.tap(find.text('تسجيل الخروج'));
    await t.pumpAndSettle();
    await t.tap(find.text('اخرج'));
    await t.pumpAndSettle();
    expect(gw.current, isNull);
    expect(find.text('زامن دلوقتي'), findsNothing); // رجعت لوحة الضيف
  });

  testWidgets('استرجاع كلمة السر: يرفض إيميلًا غير صالح، ويرسل ويرد بصياغة محايدة، ويبلغ الفشل', (t) async {
    final gw = _Gw(null);
    await t.pumpWidget(_host(const ForgotPasswordScreen(), [authGatewayProvider.overrideWithValue(gw)]));
    await t.tap(find.text('ابعت رابط الاسترجاع'));
    await t.pump();
    expect(find.text('اكتب إيميل صحيح.'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus, isTrue);
    expect(gw.resets, isEmpty);
    await t.enterText(find.byType(TextField), 'a@example.invalid');
    await t.tap(find.text('ابعت رابط الاسترجاع'));
    await t.pumpAndSettle();
    expect(gw.resets, ['a@example.invalid']);
    expect(find.textContaining('لو الإيميل ده مسجل'), findsOneWidget);
    gw.failReset = true;
    await t.tap(find.text('ابعت رابط الاسترجاع'));
    await t.pumpAndSettle();
    expect(find.textContaining('ماقدرناش نبعت'), findsOneWidget);
  });

  testWidgets('شاشة كلمة السر الجديدة: قصيرة أو غير متطابقة ترفض، والصحيحة تغيّر وتدخل', (t) async {
    final gw = _Gw(AuthIdentity(userId: 'uid-1', email: 'a@example.invalid'));
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home-reached'))),
      GoRoute(path: '/reset-password', builder: (_, _) => const ResetPasswordScreen()),
    ], initialLocation: '/reset-password');
    await t.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [authGatewayProvider.overrideWithValue(gw)],
      child: MaterialApp.router(theme: MizanTheme.dark(), routerConfig: router),
    ));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('reset-new-password')), 'short');
    await t.enterText(find.byKey(const Key('reset-again')), 'short');
    await t.tap(find.byKey(const Key('reset-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('٨ حروف'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const Key('reset-new-password'))).focusNode!.hasFocus, isTrue);
    await t.enterText(find.byKey(const Key('reset-new-password')), 'new-password-1');
    await t.enterText(find.byKey(const Key('reset-again')), 'other-password');
    await t.tap(find.byKey(const Key('reset-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('مش متطابقتين'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const Key('reset-again'))).focusNode!.hasFocus, isTrue);
    expect(t.widget<TextField>(find.byKey(const Key('reset-new-password'))).focusNode!.hasFocus, isFalse);
    expect(gw.newPasswordSet, isNull);
    await t.enterText(find.byKey(const Key('reset-again')), 'new-password-1');
    await t.tap(find.byKey(const Key('reset-save')));
    await t.pumpAndSettle();
    expect(gw.newPasswordSet, 'new-password-1');
    expect(find.text('home-reached'), findsOneWidget);
  });

  testWidgets('شاشة كلمة السر الجديدة بدون جلسة استرجاع: تطلب فتح الرابط، لا تعرض حقول، وتوفر طلب رابط جديد', (t) async {
    final gw = _Gw(null);
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: Text('home'))),
      GoRoute(path: '/reset-password', builder: (_, _) => const ResetPasswordScreen()),
      GoRoute(path: '/forgot-password', builder: (_, _) => const Scaffold(body: Text('forgot-reached'))),
    ], initialLocation: '/reset-password');
    await t.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [authGatewayProvider.overrideWithValue(gw)],
      child: MaterialApp.router(theme: MizanTheme.dark(), routerConfig: router),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('افتح رابط الاسترجاع'), findsOneWidget);
    expect(find.byKey(const Key('reset-save')), findsNothing);
    await t.tap(find.byKey(const Key('reset-request-new-link')));
    await t.pumpAndSettle();
    expect(find.text('forgot-reached'), findsOneWidget);
  });
}
