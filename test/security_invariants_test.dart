import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Static security invariants over the repository sources. These do not prove the app is safe;
/// they pin specific properties so a regression fails a test instead of shipping silently.
String _read(String p) => File(p).readAsStringSync();
Iterable<File> _dart(String dir) =>
    Directory(dir)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

void main() {
  final manifest = _read('android/app/src/main/AndroidManifest.xml');
  final gradle = _read('android/app/build.gradle.kts');

  group('release gates stay closed', () {
    test('drive backup gate is const false', () {
      expect(
        RegExp(r'const kDriveBackupEnabled = false;')
            .hasMatch(_read('lib/src/data/drive_backup.dart')),
        isTrue,
      );
    });
    test('account deletion gate is false', () {
      expect(
        RegExp(
          r'accountDeletionEnabledProvider = Provider<bool>\(\(ref\) => false\)',
        ).hasMatch(_read('lib/src/data/auth_state.dart')),
        isTrue,
      );
    });
    test('push sender gate is false', () {
      expect(
        RegExp(r'pushSenderLiveProvider = Provider<bool>\(\(ref\) => false\)')
            .hasMatch(_read('lib/src/data/push_service.dart')),
        isTrue,
      );
    });
  });

  group('android manifest', () {
    test('no auto backup, no cleartext, not debuggable', () {
      expect(manifest, contains('android:allowBackup="false"'));
      expect(manifest, isNot(contains('usesCleartextTraffic="true"')));
      expect(manifest, isNot(contains('android:debuggable="true"')));
    });
    test('only INTERNET and POST_NOTIFICATIONS permissions', () {
      final perms = RegExp(r'<uses-permission android:name="([^"]+)"')
          .allMatches(manifest)
          .map((m) => m.group(1))
          .toSet();
      expect(perms, {
        'android.permission.INTERNET',
        'android.permission.POST_NOTIFICATIONS',
      });
    });
    test('exactly one exported activity; no services, receivers or providers declared by the app', () {
      expect(RegExp('android:exported="true"').allMatches(manifest).length, 1);
      expect(manifest, isNot(contains('<service')));
      expect(manifest, isNot(contains('<receiver')));
      expect(manifest, isNot(contains('<provider')));
    });
    test(
      'deep links are limited to the two callback hosts of our own scheme',
      () {
        final filters = manifest.replaceAll(
          RegExp(r'<queries>[\s\S]*?</queries>'),
          '',
        );
        final data = RegExp(r'<data ([^/]*)/>')
            .allMatches(filters)
            .map((m) => m.group(1)!.trim())
            .toList();
        expect(data.where((d) => !d.contains('android:mimeType')).toSet(), {
          'android:scheme="app.mizan.mizan" android:host="reset-callback"',
          'android:scheme="app.mizan.mizan" android:host="login-callback"',
        });
      },
    );
    test('auto-backup and device-transfer exclude everything', () {
      for (final f in ['backup_rules.xml', 'data_extraction_rules.xml']) {
        final x = _read('android/app/src/main/res/xml/$f');
        for (final d in [
          'root',
          'file',
          'database',
          'sharedpref',
          'external',
        ]) {
          expect(x, contains('domain="$d"'), reason: '$f must exclude $d');
        }
      }
    });
  });

  group('build config', () {
    test('release build never falls back to the debug key', () {
      final rel = RegExp(
        r'release \{[^}]*\}',
        dotAll: true,
      ).firstMatch(gradle)!.group(0)!;
      expect(
        rel,
        contains(
          'if (hasReleaseKey) signingConfigs.getByName("release") else null',
        ),
      );
      expect(rel, isNot(contains('getByName("debug")')));
    });
    test('pinned debug keystore uses the public debug alias only', () {
      expect(gradle, contains('ci/mizan-debug.keystore'));
      expect(gradle, contains('keyAlias = "androiddebugkey"'));
    });
  });

  group('source hygiene', () {
    final files = _dart('lib').toList();
    test('no cleartext http URLs in app code', () {
      for (final f in files) {
        final bad = RegExp(r'''['"]http://(?!localhost|127\.0\.0\.1)''')
            .allMatches(f.readAsStringSync());
        expect(bad, isEmpty, reason: f.path);
      }
    });
    test('no embedded secrets or private keys', () {
      final pats = [
        RegExp(r'AIza[0-9A-Za-z_\-]{30,}'),
        RegExp(r'BEGIN (RSA |EC )?PRIVATE KEY'),
        RegExp(r'service_role'),
        RegExp(r'sk_live_'),
        RegExp(r'eyJhbGciOi[A-Za-z0-9_\-]{20,}'),
        RegExp(r'GOCSPX-'),
      ];
      for (final f in files) {
        final s = f.readAsStringSync();
        for (final p in pats) {
          expect(
            p.hasMatch(s),
            isFalse,
            reason: '${f.path} matches ${p.pattern}',
          );
        }
      }
    });
    test('debug printing only under kDebugMode', () {
      for (final f in files) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          if (RegExp(r'\b(print|debugPrint)\(').hasMatch(lines[i]) &&
              !lines[i].trimLeft().startsWith('//')) {
            expect(
              lines[i],
              contains('kDebugMode'),
              reason: '${f.path}:${i + 1}',
            );
          }
        }
      }
    });
    test('SQL string interpolation only uses fixed table-name identifiers', () {
      final allowed = RegExp(r'\$(\{t\.name\}|table\b|n\b|t\b)');
      for (final f in files) {
        final lines = f.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final l = lines[i];
          final isSql = RegExp(
            r'''(select|execute|rawQuery)\(\s*['"][^'"]*(SELECT|INSERT|UPDATE|DELETE|ALTER|DROP)''',
            caseSensitive: false,
          ).hasMatch(l);
          if (isSql && l.contains(r'$')) {
            expect(
              allowed.hasMatch(l),
              isTrue,
              reason: 'unexpected interpolation ${f.path}:${i + 1}',
            );
            // values must still be bound with ? placeholders, never interpolated
            expect(
              RegExp(r'(=|VALUES)\s*\(?\$').hasMatch(l),
              isFalse,
              reason: 'value interpolation ${f.path}:${i + 1}',
            );
          }
        }
      }
    });
    test('url_launcher only used for external app launches', () {
      for (final f in files) {
        final s = f.readAsStringSync();
        if (s.contains('launchUrl(')) {
          expect(s, contains('LaunchMode.externalApplication'), reason: f.path);
        }
      }
    });
  });

  group('supabase', () {
    test('every public table in migrations enables row level security', () {
      final created = <String>{};
      final rls = <String>{};
      for (final f in Directory(
        'supabase/migrations',
      ).listSync().whereType<File>()) {
        final s = f.readAsStringSync();
        for (final m in RegExp(
          r'create table (?:if not exists )?public\.(\w+)',
          caseSensitive: false,
        ).allMatches(s)) {
          created.add(m.group(1)!);
        }
        for (final m in RegExp(
          r'alter table (?:only )?public\.(\w+) enable row level security',
          caseSensitive: false,
        ).allMatches(s)) {
          rls.add(m.group(1)!);
        }
      }
      expect(created, isNotEmpty);
      expect(created.difference(rls), isEmpty, reason: 'tables without RLS');
    });
    test('security definer functions pin search_path', () {
      for (final f in Directory(
        'supabase/migrations',
      ).listSync().whereType<File>()) {
        final s = f.readAsStringSync();
        for (final m in RegExp(
          r'create (?:or replace )?function[\s\S]*?security definer[\s\S]*?(?=\$\$|as \$)',
          caseSensitive: false,
        ).allMatches(s)) {
          expect(
            m.group(0)!.toLowerCase(),
            contains('search_path'),
            reason: f.path,
          );
        }
      }
    });
  });
}
