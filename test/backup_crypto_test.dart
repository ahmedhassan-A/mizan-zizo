import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/backup_crypto.dart';
import 'package:mizan/src/data/backup_service.dart';

/// اختبارات طبقة تشفير النسخة الاحتياطية. معاملات KDF صغيرة داخل الاختبارات
/// للسرعة؛ ملف الاختبار الوحيد بالمعاملات الافتراضية (OWASP baseline) هو
/// «default profile roundtrip» الذي يقيس أيضًا أن التكلفة عملية.
void main() {
  const fast = BackupKdfParams(memoryKiB: 1024, iterations: 1, parallelism: 1);
  const phrase = 'عبارة سر طويلة ومخصّصة للنسخة الاحتياطية ٩٨٧٦';

  group('roundtrip', () {
    test('encrypt then decrypt returns the exact original bytes', () async {
      final plain = utf8.encode('{"format":"mizan-backup","bags":[]} تعليق عربي');
      final encrypted = await encryptBackupBytes(plain, phrase, params: fast);
      expect(isEncryptedBackupBytes(encrypted), isTrue);
      final decrypted = await decryptBackupBytes(encrypted, phrase);
      expect(decrypted, plain);
    });

    test('empty payload roundtrips', () async {
      final encrypted = await encryptBackupBytes(const <int>[], phrase, params: fast);
      final decrypted = await decryptBackupBytes(encrypted, phrase);
      expect(decrypted, isEmpty);
    });

    test('default OWASP profile roundtrips within practical time', () async {
      final plain = utf8.encode('{"format":"mizan-backup"}');
      final encrypted = await encryptBackupBytes(plain, phrase);
      final decrypted = await decryptBackupBytes(encrypted, phrase);
      expect(decrypted, plain);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('failure atomicity', () {
    test('wrong passphrase fails and returns nothing', () async {
      final plain = utf8.encode('secret-data');
      final encrypted = await encryptBackupBytes(plain, phrase, params: fast);
      await expectLater(
        decryptBackupBytes(encrypted, 'عبارة أخرى خاطئة تمامًا'),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('flipped ciphertext byte fails authentication', () async {
      final plain = utf8.encode('{"x":1}');
      final encrypted = await encryptBackupBytes(plain, phrase, params: fast);
      final tampered = Uint8List.fromList(encrypted)..[encrypted.length - 20] ^= 0xFF;
      await expectLater(
        decryptBackupBytes(tampered, phrase),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('truncated file fails before any KDF work', () async {
      final plain = utf8.encode('{"x":1}');
      final encrypted = await encryptBackupBytes(plain, phrase, params: fast);
      final truncated = encrypted.sublist(0, encrypted.length - 10);
      await expectLater(
        decryptBackupBytes(truncated, phrase),
        throwsA(isA<BackupFormatException>()),
      );
    });
  });

  group('hostile headers rejected before resource use', () {
    Future<List<int>> mutate(List<int> base, void Function(ByteData) edit) async {
      final copy = Uint8List.fromList(base);
      edit(ByteData.sublistView(copy));
      return copy;
    }

    test('absurd memory parameter rejected without attempting derivation', () async {
      final encrypted = await encryptBackupBytes(utf8.encode('x'), phrase, params: fast);
      final hostile = await mutate(encrypted, (bd) => bd.setUint32(6, 0xFFFFFFFF, Endian.little));
      final sw = Stopwatch()..start();
      await expectLater(
        decryptBackupBytes(hostile, phrase),
        throwsA(isA<BackupFormatException>()),
      );
      // رفض فوري من الترويسة: لو حاول الاشتقاق لاستغرق دقائق/ذاكرة هائلة.
      expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
    });

    test('excessive iterations rejected', () async {
      final encrypted = await encryptBackupBytes(utf8.encode('x'), phrase, params: fast);
      final hostile = await mutate(encrypted, (bd) => bd.setUint8(10, 255));
      await expectLater(
        decryptBackupBytes(hostile, phrase),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('excessive parallelism rejected', () async {
      final encrypted = await encryptBackupBytes(utf8.encode('x'), phrase, params: fast);
      final hostile = await mutate(encrypted, (bd) => bd.setUint8(11, 64));
      await expectLater(
        decryptBackupBytes(hostile, phrase),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('unknown version rejected', () async {
      final encrypted = await encryptBackupBytes(utf8.encode('x'), phrase, params: fast);
      final hostile = await mutate(encrypted, (bd) => bd.setUint8(4, 99));
      await expectLater(
        decryptBackupBytes(hostile, phrase),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('non-backup bytes are not recognized as encrypted', () async {
      final plainJson = utf8.encode('{"format":"mizan-backup","formatVersion":3}');
      expect(isEncryptedBackupBytes(plainJson), isFalse);
      await expectLater(
        decryptBackupBytes(plainJson, phrase),
        throwsA(isA<BackupFormatException>()),
      );
    });
  });

  group('randomness and format', () {
    test('two encryptions of the same input differ (random salt and nonce)', () async {
      final plain = utf8.encode('same-input');
      final a = await encryptBackupBytes(plain, phrase, params: fast);
      final b = await encryptBackupBytes(plain, phrase, params: fast);
      expect(a, isNot(equals(b)));
      // وكلاهما يُفك لنفس المحتوى.
      expect(await decryptBackupBytes(a, phrase), plain);
      expect(await decryptBackupBytes(b, phrase), plain);
    });

    test('kdf params are read back from the header, not hardcoded', () async {
      const custom = BackupKdfParams(memoryKiB: 2048, iterations: 3, parallelism: 2);
      final plain = utf8.encode('custom-params');
      final encrypted = await encryptBackupBytes(plain, phrase, params: custom);
      expect(await decryptBackupBytes(encrypted, phrase), plain);
    });
  });

  group('old plain-format compatibility', () {
    test('backupTextFromPickedBytes passes plain JSON through unchanged', () async {
      final plain = utf8.encode('{"format":"mizan-backup"}');
      expect(await backupTextFromPickedBytes(plain), '{"format":"mizan-backup"}');
    });

    test('encrypted file without passphrase asks for it honestly', () async {
      final encrypted = await encryptBackupBytes(utf8.encode('x'), phrase, params: fast);
      await expectLater(
        backupTextFromPickedBytes(encrypted),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('encrypted file with passphrase decodes to original JSON', () async {
      const json = '{"format":"mizan-backup","نص":"عربي"}';
      final encrypted = await encryptBackupBytes(utf8.encode(json), phrase, params: fast);
      expect(await backupTextFromPickedBytes(encrypted, passphrase: phrase), json);
    });
  });
}
