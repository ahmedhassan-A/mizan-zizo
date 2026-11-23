import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/more/backup_panel.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  Future<void> run(WidgetTester t, RestoreResult r, RestoreMode choose, String expected, {String? absent}) async {
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    final text = encodeBackup(readSnapshot(db), now: DateTime.utc(2026, 11, 23));
    var calls = 0;
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: BackupPanel(
              pickBytes: () async => utf8.encode(text),
              restoreRunner: (a, b, c) {
                calls++;
                return r;
              },
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('استعادة من ملف'));
    await t.pumpAndSettle();
    await t.tap(find.text(choose == RestoreMode.merge ? 'دمج' : 'استبدال'));
    await t.pumpAndSettle();
    expect(calls, 1, reason: 'محاولة واحدة فقط، بلا إعادة تلقائية');
    expect(find.textContaining(expected), findsOneWidget);
    if (absent != null) expect(find.textContaining(absent), findsNothing);
    expect(t.takeException(), isNull);
  }

  testWidgets('نجاح الدمج', (t) => run(t, RestoreResult.applied, RestoreMode.merge, 'تم الدمج'));
  testWidgets('نجاح الاستبدال', (t) => run(t, RestoreResult.applied, RestoreMode.replace, 'تم الاستبدال'));
  testWidgets('تراجع مؤكد: «زي ما كانت» ولا شيء عن الجهل بالحالة',
      (t) => run(t, RestoreResult.rolledBack, RestoreMode.replace, 'بياناتك زي ما كانت بالظبط', absent: 'مش قادرين نتأكد'));
  testWidgets('مجهول: لا ادعاء بأن شيئًا لم يتغير، ويُطلب الفحص قبل المحاولة',
      (t) => run(t, RestoreResult.unknown, RestoreMode.replace, 'مش قادرين نتأكد', absent: 'زي ما كانت بالظبط'));
}
