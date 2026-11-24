import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/backup_crypto.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/more/backup_panel.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  late PortfolioDb pf;
  setUp(() => pf = PortfolioDb.openAt(':memory:'));
  tearDown(() => pf.close());

  final plain = encodeBackup(const BackupSnapshot(), now: DateTime.utc(2026, 11, 24));

  Future<void> pump(WidgetTester t, List<int> bytes, List<RestoreMode> ran) async {
    await t.pumpWidget(ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), portfolioDbProvider.overrideWith((ref) async => pf)],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(
          body: BackupPanel(
            pickBytes: () async => bytes,
            restoreRunner: (_, __, m) {
              ran.add(m);
              return RestoreResult.applied;
            },
          ),
        )),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('ملف مشفّر + كلمة سر صحيحة: يظهر الحوار ثم المعاينة والاستعادة', (t) async {
    final enc = await t.runAsync(() => encryptBackupBytes(utf8.encode(plain), 'correct-pass-1'));
    final ran = <RestoreMode>[];
    await pump(t, enc!, ran);
    await t.tap(find.text('استعادة من ملف'));
    await t.pumpAndSettle();
    expect(find.text('النسخة مشفّرة'), findsOneWidget);
    await t.enterText(find.byKey(const Key('restorePass')), 'correct-pass-1');
    await t.tap(find.text('افتح'));
    for (var i = 0; i < 40; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pumpAndSettle();
    expect(find.text('استعادة من ملف'), findsWidgets);
    await t.tap(find.text('دمج'));
    await t.pumpAndSettle();
    expect(ran, [RestoreMode.merge]);
  });

  testWidgets('كلمة سر غلط: رسالة صادقة ولا استعادة', (t) async {
    final enc = await t.runAsync(() => encryptBackupBytes(utf8.encode(plain), 'correct-pass-1'));
    final ran = <RestoreMode>[];
    await pump(t, enc!, ran);
    await t.tap(find.text('استعادة من ملف'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('restorePass')), 'wrong-pass-99');
    await t.tap(find.text('افتح'));
    for (var i = 0; i < 40; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pumpAndSettle();
    expect(find.textContaining('غير صحيحة'), findsOneWidget);
    expect(ran, isEmpty);
  });

  testWidgets('ملف قديم غير مشفّر يُستعاد بلا طلب كلمة سر', (t) async {
    final ran = <RestoreMode>[];
    await pump(t, utf8.encode(plain), ran);
    await t.tap(find.text('استعادة من ملف'));
    await t.pumpAndSettle();
    expect(find.text('النسخة مشفّرة'), findsNothing);
    await t.tap(find.text('استبدال'));
    await t.pumpAndSettle();
    expect(ran, [RestoreMode.replace]);
  });
}
