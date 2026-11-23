import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/data/alerts_db.dart' show AlertEvent;
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/sync_providers.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/features/more/sync_conflicts_screen.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

/// حالة التحميل (5.10) في شاشتين ما كان لهما اختبار: هيكل بدل دوّار، والتسمية «بيحمّل».
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  Future<void> pump(WidgetTester t, Widget home, List<Override> o) async {
    await t.pumpWidget(ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), ...o],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: home),
      ),
    ));
    await t.pump(const Duration(milliseconds: 50));
  }

  testWidgets('تعارضات المزامنة أثناء التحميل: هيكل وبلا دوّار', (t) async {
    final never = Completer<List<dynamic>>();
    await pump(t, const SyncConflictsScreen(), [
      conflictsProvider.overrideWith((ref) => never.future.then((_) => throw StateError('x'))),
    ]);
    expect(find.byType(SkeletonBlocks), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('بيحمّل'), findsWidgets);
  });

  testWidgets('تنبيهات أثناء التحميل: هيكل وبلا دوّار', (t) async {
    final never = Completer<void>();
    await pump(t, const AlertsHome(), [
      alertRulesProvider.overrideWith(() => _SlowRules(never.future)),
    ]);
    expect(find.byType(SkeletonBlocks), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    never.complete();
    await t.pump(const Duration(milliseconds: 50));
  });

  testWidgets('اتفعلت أثناء التحميل: هيكل وبلا دوّار، وبعد الاكتمال تظهر الحالة الفارغة الصادقة', (t) async {
    final gate = Completer<List<AlertEvent>>();
    await pump(t, const AlertsHome(initialFired: true), [
      alertEventsProvider.overrideWith((ref) => gate.future),
    ]);
    expect(find.byType(SkeletonBlocks), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('بيحمّل'), findsWidgets);
    gate.complete(const <AlertEvent>[]);
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byType(SkeletonBlocks), findsNothing);
  });
}

class _SlowRules extends AlertRulesController {
  _SlowRules(this.gate);
  final Future<void> gate;
  @override
  Future<List<AlertRule>> build() async {
    await gate;
    return const [];
  }
}
