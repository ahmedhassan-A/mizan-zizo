import 'support/flutter_paths.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/backup_crypto.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/more/backup_panel.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}


/// دليل بصري حقيقي (خط IBM Plex Sans Arabic الفعلي) للوحة النسخ وحواري كلمة السر
/// عند الخط العادي والكبير (2x). سجلات للمقارنة؛ الاعتماد بالفحص بالعين على اللقطات.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  Future<void> boot(WidgetTester t, double scale, List<int> bytes) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final pf = PortfolioDb.openAt(':memory:');
    addTearDown(pf.close);
    await t.pumpWidget(ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), portfolioDbProvider.overrideWith((ref) async => pf)],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: SingleChildScrollView(child: BackupPanel(pickBytes: () async => bytes))),
        ),
      ),
    ));
    await t.pumpAndSettle();
  }

  for (final scale in [1.0, 2.0]) {
    final tag = scale == 1.0 ? 'x1' : 'x2';
    testWidgets('backup panel $tag', (t) async {
      await boot(t, scale, const []);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/backup_panel_$tag.png'));
    });
    testWidgets('new passphrase dialog $tag (with validation error)', (t) async {
      await boot(t, scale, const []);
      await t.tap(find.text('نزّل نسخة احتياطية'));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('backupPass')), 'short');
      await t.tap(find.text('شفّر ونزّل'));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/backup_pass_dialog_$tag.png'));
    });
    testWidgets('ask passphrase dialog $tag', (t) async {
      final enc = await t.runAsync(() => encryptBackupBytes(utf8.encode('{}'), 'correct-pass-1'));
      await boot(t, scale, enc!);
      await t.tap(find.text('استعادة من ملف'));
      await t.pumpAndSettle();
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/restore_pass_dialog_$tag.png'));
    });
  }
}
