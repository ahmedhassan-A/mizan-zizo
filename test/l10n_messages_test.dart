import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/backup_service.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:mizan/src/data/sync_providers.dart';

void main() {
  tearDown(() => UiLang.english = false);

  test('syncDoneMessage: Arabic and English carry the same counts, no cross-language leakage', () {
    final rep = SyncReport()
      ..pushed = 3
      ..pulledNew = 2
      ..pulledUpdated = 1
      ..deletedLocal = 1
      ..conflicts = 2;
    UiLang.english = false;
    final ar = syncDoneMessage(rep);
    expect(ar, contains('3 اترفع'));
    expect(ar, contains('3 اتسحب'));
    expect(ar, contains('2 تعارض'));
    UiLang.english = true;
    final en = syncDoneMessage(rep);
    expect(en, contains('3 uploaded'));
    expect(en, contains('3 downloaded'));
    expect(en, contains('2 conflict'));
    expect(RegExp(r'[\u0600-\u06FF]').hasMatch(en), isFalse);
  });

  test('BackupFormatException: English UI gets English with no Arabic letters, Arabic UI keeps Arabic', () {
    String reject(String text) {
      try {
        decodeBackup(text);
        fail('expected BackupFormatException');
      } on BackupFormatException catch (e) {
        return e.message;
      }
    }

    UiLang.english = false;
    final ar = reject('not json');
    expect(ar, contains('مش نسخة احتياطية'));
    UiLang.english = true;
    final en = reject('not json');
    expect(en, contains('not a Mizan backup'));
    expect(RegExp(r'[\u0600-\u06FF]').hasMatch(en), isFalse);
    UiLang.english = false;
    final arBig = reject('x' * (kBackupMaxChars + 1));
    expect(arBig, contains('الملف مرفوض'));
    UiLang.english = true;
    final enBig = reject('x' * (kBackupMaxChars + 1));
    expect(enBig, startsWith('File rejected:'));
    expect(RegExp(r'[\u0600-\u06FF]').hasMatch(enBig), isFalse);
  });
}
