import 'package:mizan/src/features/widgets/mizan_segmented.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

/// الرابط العميق /alerts?tab=fired (3.7) يفتح تبويب «اتفعلت»؛ بلا معامل يبقى «نشطة».
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  Future<Set<int>> selected(WidgetTester t, {required bool fired}) async {
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        alertsDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: AlertsHome(initialFired: fired))),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    final sb = t.widget<MizanSegmented<int>>(find.byType(MizanSegmented<int>));
    return {sb.selected};
  }

  testWidgets('initialFired يفتح تبويب اتفعلت', (t) async {
    expect(await selected(t, fired: true), {1});
  });
  testWidgets('الافتراضي تبويب النشطة', (t) async {
    expect(await selected(t, fired: false), {0});
  });
}
