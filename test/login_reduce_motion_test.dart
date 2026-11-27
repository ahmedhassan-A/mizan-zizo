import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/features/auth/login_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

class _Gw implements AuthGateway {
  @override
  AuthIdentity? get current => null;
  @override
  Stream<AuthIdentity?> get changes => const Stream.empty();
  @override
  Future<AuthIdentity> signIn(String e, String p) async => throw const AuthFailure('x');
  @override
  Future<SignUpOutcome> signUp(String e, String p) async => throw UnimplementedError();
  @override
  Future<void> signOut() async {}
  @override
  Future<void> sendPasswordReset(String email) async {}
  @override
  Stream<void> get passwordRecovery => const Stream.empty();
  @override
  Future<AuthIdentity> updatePassword(String newPassword) async => throw UnimplementedError();
}

Finder get _wave => find.byWidgetPredicate((w) => w is CustomPaint && w.painter is GoldRibbonPainter);

double _phase(WidgetTester t) => (t.widget<CustomPaint>(_wave).painter as GoldRibbonPainter).t;

void main() {
  final reduce = ValueNotifier<bool>(false);
  Future<void> show(WidgetTester t) async {
    await t.pumpWidget(ProviderScope(
      overrides: [authGatewayProvider.overrideWithValue(_Gw())],
      child: ValueListenableBuilder<bool>(
        valueListenable: reduce,
        builder: (c, r, _) => MaterialApp(
          theme: MizanTheme.dark(),
          builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(disableAnimations: r), child: child!),
          home: const Directionality(textDirection: TextDirection.rtl, child: LoginScreen()),
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
  }

  testWidgets('تقليل الحركة: الموجات المتحركة غير مرسومة، والشاشة تعمل، وعند الإلغاء تعود', (t) async {
    reduce.value = true;
    await show(t);
    // تحت تقليل الحركة: الشرائط ثابتة (نفس الطور مهما مر الزمن)، والشاشة تعمل.
    expect(_wave, findsOneWidget);
    final frozen = _phase(t);
    await t.pump(const Duration(seconds: 3));
    expect(_phase(t), frozen);
    expect(find.byType(TextField), findsWidgets);
    expect(t.takeException(), isNull);
    // الحركة العادية: الطور يتقدم مع الزمن.
    reduce.value = false;
    await t.pump(const Duration(milliseconds: 100));
    final a = _phase(t);
    await t.pump(const Duration(seconds: 2));
    expect(_phase(t), isNot(a));
    // التبديل مرة أخرى يجمّد فورًا.
    reduce.value = true;
    await t.pump(const Duration(milliseconds: 100));
    final b = _phase(t);
    await t.pump(const Duration(seconds: 2));
    expect(_phase(t), b);
    expect(find.byType(TextField), findsWidgets);
  });
}
