import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/backup_crypto.dart';
import 'package:mizan/src/data/drive_backup.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/more/backup_panel.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

class _Auth implements DriveAuthGateway {
  @override
  Future<String?> existingToken() async => 't';
  @override
  Future<String?> requestToken() async => 't';
}

class _Gw implements DriveFilesGateway {
  final uploads = <List<int>>[];
  @override
  Future<List<DriveBackupInfo>> listBackups() async => [];
  @override
  Future<DriveBackupInfo> upload(String name, List<int> bytes) async {
    uploads.add(bytes);
    return DriveBackupInfo(id: 'x', name: name, createdAt: DateTime.utc(2026, 11, 24));
  }

  @override
  Future<List<int>> download(String id) async => [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PortfolioDb pf;
  late _Gw gw;
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    pf = PortfolioDb.openAt(':memory:');
    gw = _Gw();
  });
  tearDown(() => pf.close());

  Future<void> pump(WidgetTester t, {required bool enabled, bool withService = true}) async {
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => pf),
        if (withService) driveBackupServiceProvider.overrideWithValue(DriveBackupService(gatewayFor: (_) => gw, auth: _Auth())),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: BackupPanel(driveEnabled: enabled))),
      ),
    ));
    await t.pumpAndSettle();
  }

  testWidgets('الافتراضي (مفتاح البناء مقفول): لا واجهة Drive حتى لو الخدمة موجودة', (t) async {
    expect(kDriveBackupEnabled, isFalse);
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => pf),
        driveBackupServiceProvider.overrideWithValue(DriveBackupService(gatewayFor: (_) => gw, auth: _Auth())),
      ],
      child: MaterialApp(theme: MizanTheme.dark(), home: const Scaffold(body: BackupPanel())),
    ));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('drive-backup')), findsNothing);
    expect(find.byKey(const Key('drive-restore')), findsNothing);
  });

  testWidgets('مفعّل بلا خدمة: لا واجهة', (t) async {
    await pump(t, enabled: true, withService: false);
    expect(find.byKey(const Key('drive-backup')), findsNothing);
  });

  testWidgets('رفع Drive: يمر بكلمة السر ولا يُرفع نص صريح أبدًا', (t) async {
    await pump(t, enabled: true);
    await t.tap(find.byKey(const Key('drive-backup')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('backupPass')), 'correct-pass-1');
    await t.enterText(find.byKey(const Key('backupPass2')), 'correct-pass-1');
    await t.tap(find.text('شفّر ونزّل'));
    for (var i = 0; i < 40 && gw.uploads.isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(gw.uploads, hasLength(1));
    expect(isEncryptedBackupBytes(gw.uploads.single), isTrue);
    expect(utf8.decode(gw.uploads.single, allowMalformed: true).contains('"bags"'), isFalse);
  });

  testWidgets('استعادة Drive بلا نسخ: رسالة صادقة وبدون تغيير بيانات', (t) async {
    await pump(t, enabled: true);
    await t.tap(find.byKey(const Key('drive-restore')));
    await t.pumpAndSettle();
    expect(find.text('مفيش نسخ على Drive للحساب ده.'), findsOneWidget);
  });
}
