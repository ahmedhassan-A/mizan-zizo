import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/more/account_panel.dart';
import 'package:mizan/src/theme/app_theme.dart';

class _Gw implements AuthGateway, AccountDeleter {
  AuthIdentity? _cur = const AuthIdentity(userId: 'uid-1', email: 'a@example.invalid');
  final _c = StreamController<AuthIdentity?>.broadcast();
  bool failDelete = false;
  int deleteCalls = 0;
  int signInCalls = 0;
  int signOutCalls = 0;
  @override
  AuthIdentity? get current => _cur;
  @override
  Stream<AuthIdentity?> get changes => _c.stream;
  @override
  Future<AuthIdentity> signIn(String e, String p) async {
    signInCalls++;
    if (p != 'right-pass-1') throw const AuthFailure('كلمة السر غلط');
    return _cur!;
  }
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {
    signOutCalls++;
    _cur = null;
  }
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String p) async => throw UnimplementedError();
  @override
  Future<void> deleteMyAccount() async {
    deleteCalls++;
    if (failDelete) throw const AuthFailure('network');
    _cur = null;
  }
}

Widget _host(_Gw gw, {required bool enabled}) => ProviderScope(
      overrides: [
        authGatewayProvider.overrideWithValue(gw),
        accountDeleterProvider.overrideWithValue(gw),
        accountDeletionEnabledProvider.overrideWithValue(enabled),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: const Scaffold(body: SingleChildScrollView(child: AccountPanel()))),
      ),
    );

void main() {
  tearDown(() => UiLang.english = false);

  testWidgets('English UI: instruction shows DELETE, wrong token stays locked, DELETE unlocks', (t) async {
    UiLang.english = true;
    final gw = _Gw();
    await t.pumpWidget(_host(gw, enabled: true));
    await t.tap(find.byKey(const Key('delete-account-entry')));
    await t.pumpAndSettle();
    expect(find.text('Type "DELETE" to confirm'), findsOneWidget);
    TextButton btn() => t.widget<TextButton>(find.byKey(const Key('delete-confirm-button')));
    await t.enterText(find.byKey(const Key('delete-confirm-field')), 'DELET');
    await t.enterText(find.byKey(const Key('delete-password-field')), 'right-pass-1');
    await t.pump();
    expect(btn().onPressed, isNull, reason: 'wrong token stays locked');
    await t.enterText(find.byKey(const Key('delete-confirm-field')), 'DELETE');
    await t.pump();
    expect(btn().onPressed, isNotNull);
    await t.tap(find.byKey(const Key('delete-confirm-button')));
    await t.pumpAndSettle();
    expect(gw.deleteCalls, 1);
  });

  testWidgets('المفتاح مطفأ: لا زر حذف', (t) async {
    await t.pumpWidget(_host(_Gw(), enabled: false));
    expect(find.byKey(const Key('delete-account-entry')), findsNothing);
  });

  testWidgets('زر الحذف مقفول حتى كتابة كلمة التأكيد، والإلغاء لا يستدعي شيئًا', (t) async {
    final gw = _Gw();
    await t.pumpWidget(_host(gw, enabled: true));
    await t.tap(find.byKey(const Key('delete-account-entry')));
    await t.pumpAndSettle();
    TextButton btn() => t.widget<TextButton>(find.byKey(const Key('delete-confirm-button')));
    expect(btn().onPressed, isNull);
    await t.enterText(find.byKey(const Key('delete-confirm-field')), 'احذ');
    await t.pump();
    expect(btn().onPressed, isNull);
    await t.tap(find.text('إلغاء'));
    await t.pumpAndSettle();
    expect(gw.deleteCalls, 0);
  });

  testWidgets('فشل الحذف: رسالة صادقة والمستخدم يبقى داخلًا', (t) async {
    final gw = _Gw()..failDelete = true;
    await t.pumpWidget(_host(gw, enabled: true));
    await t.tap(find.byKey(const Key('delete-account-entry')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('delete-confirm-field')), 'احذف');
    await t.enterText(find.byKey(const Key('delete-password-field')), 'right-pass-1');
    await t.pump();
    await t.tap(find.byKey(const Key('delete-confirm-button')));
    await t.pumpAndSettle();
    expect(gw.deleteCalls, 1);
    expect(find.textContaining('حسابك لسه زي ما هو'), findsOneWidget);
    expect(find.byKey(const Key('delete-account-entry')), findsOneWidget, reason: 'لسه داخل');
  });

  testWidgets('نجاح الحذف: يرجع ضيفًا ورسالة صادقة', (t) async {
    final gw = _Gw();
    await t.pumpWidget(_host(gw, enabled: true));
    await t.tap(find.byKey(const Key('delete-account-entry')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('delete-confirm-field')), 'احذف');
    await t.enterText(find.byKey(const Key('delete-password-field')), 'right-pass-1');
    await t.pump();
    await t.tap(find.byKey(const Key('delete-confirm-button')));
    await t.pumpAndSettle();
    expect(gw.deleteCalls, 1);
    expect(find.byKey(const Key('delete-account-entry')), findsNothing);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
  });

  testWidgets('كلمة سر غلط: لا حذف والحساب باقٍ والرسالة صادقة', (t) async {
    final gw = _Gw();
    await t.pumpWidget(_host(gw, enabled: true));
    await t.tap(find.byKey(const Key('delete-account-entry')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('delete-confirm-field')), 'احذف');
    await t.enterText(find.byKey(const Key('delete-password-field')), 'wrong');
    await t.pump();
    await t.tap(find.byKey(const Key('delete-confirm-button')));
    await t.pumpAndSettle();
    expect(gw.signInCalls, 1);
    expect(gw.deleteCalls, 0, reason: 'التحقق فشل: لا يُنفَّذ الحذف');
    expect(find.textContaining('كلمة السر غلط'), findsOneWidget);
    expect(find.byKey(const Key('delete-account-entry')), findsOneWidget);
  });

  testWidgets('كلمة الحذف وحدها لا تكفي: الزر مقفول بدون كلمة سر', (t) async {
    final gw = _Gw();
    await t.pumpWidget(_host(gw, enabled: true));
    await t.tap(find.byKey(const Key('delete-account-entry')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('delete-confirm-field')), 'احذف');
    await t.pump();
    expect(t.widget<TextButton>(find.byKey(const Key('delete-confirm-button'))).onPressed, isNull);
  });

  test('ترتيب الحذف: فشل الـRPC لا يشغّل خطافات الخروج (علامة الإشعارات وصفوف الجهاز تبقى)؛ النجاح يشغّلها بعده', () async {
    final hooks = <String>[];
    Future<void> hook() async => hooks.add('hook');
    for (final fail in [true, false]) {
      hooks.clear();
      final gw = _Gw()..failDelete = fail;
      final c = ProviderContainer(overrides: [
        authGatewayProvider.overrideWithValue(gw),
        accountDeleterProvider.overrideWithValue(gw),
        signOutHooksProvider.overrideWithValue([hook]),
      ]);
      addTearDown(c.dispose);
      c.read(authProvider);
      Object? err;
      try {
        await c.read(authProvider.notifier).deleteAccount('right-pass-1');
      } catch (e) {
        err = e;
      }
      if (fail) {
        expect(err, isNotNull);
        expect(hooks, isEmpty, reason: 'فشل الحذف: لا تنظيف');
        expect(gw.signOutCalls, 0, reason: 'فشل الحذف: الجلسة باقية');
      } else {
        expect(err, isNull);
        expect(hooks, ['hook']);
        expect(gw.signOutCalls, 1, reason: 'نجاح الحذف: مسح الجلسة المحلية صراحة');
        expect(c.read(authProvider).status, AuthStatus.guest);
      }
    }
  });
}
