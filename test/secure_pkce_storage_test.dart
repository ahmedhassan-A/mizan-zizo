import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/secure_pkce_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Fake extends FlutterSecureStorage {
  _Fake({this.failRead = false, this.failWrite = false, this.failDelete = false});
  final Map<String, String> m = {};
  final bool failRead, failWrite, failDelete;
  @override
  Future<String?> read({required String key, iOptions, aOptions, lOptions, webOptions, mOptions, wOptions}) async {
    if (failRead) throw Exception('read');
    return m[key];
  }

  @override
  Future<void> write({required String key, required String? value, iOptions, aOptions, lOptions, webOptions, mOptions, wOptions}) async {
    if (failWrite) throw Exception('write');
    m[key] = value!;
  }

  @override
  Future<void> delete({required String key, iOptions, aOptions, lOptions, webOptions, mOptions, wOptions}) async {
    if (failDelete) throw Exception('delete');
    m.remove(key);
  }
}

void main() {
  const k = 'supabase.auth.token-code-verifier'; // المفتاح الذي يستعمله gotrue 2.27.3 للمُثبِّت
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('verifier round-trips through secure storage only, never SharedPreferences', () async {
    final f = _Fake();
    final s = SecurePkceStorage(secure: f);
    await s.setItem(key: k, value: 'V/passwordRecovery');
    expect(f.m[k], 'V/passwordRecovery');
    expect(await s.getItem(key: k), 'V/passwordRecovery');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
    await s.removeItem(key: k);
    expect(await s.getItem(key: k), isNull);
    expect(f.m.containsKey(k), isFalse);
  });

  test('write failure throws (no challenge sent that cannot be completed)', () async {
    final s = SecurePkceStorage(secure: _Fake(failWrite: true));
    await expectLater(s.setItem(key: k, value: 'V'), throwsException);
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
  });

  test('read failure is "no verifier" (fail closed, no crash)', () async {
    final f = _Fake()..m[k] = 'V';
    expect(await SecurePkceStorage(secure: _Fake(failRead: true)).getItem(key: k), isNull);
    expect(f.m[k], 'V');
  });

  test('legacy SharedPreferences verifier migrates to secure storage and survives a failed exchange', () async {
    SharedPreferences.setMockInitialValues({k: 'LEGACY/passwordRecovery'});
    final f = _Fake();
    final s = SecurePkceStorage(secure: f);
    expect(await s.getItem(key: k), 'LEGACY/passwordRecovery');
    expect(f.m[k], 'LEGACY/passwordRecovery', reason: 'مُهاجر إلى التخزين الآمن قبل حذف النص');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
    // تبديل فاشل مؤقتًا (لا removeItem): المحاولة التالية تجد المُثبِّت ولا تضطر المستخدم لطلب رابط جديد
    expect(await s.getItem(key: k), 'LEGACY/passwordRecovery', reason: 'إعادة المحاولة بعد فشل مؤقت');
    await s.removeItem(key: k); // gotrue يحذف بعد التبديل الناجح
    expect(await s.getItem(key: k), isNull);
    expect(f.m.containsKey(k), isFalse);
  });

  test('secure-write failure during migration fails closed and keeps the legacy plaintext for a later retry', () async {
    SharedPreferences.setMockInitialValues({k: 'LEGACY'});
    final s = SecurePkceStorage(secure: _Fake(failWrite: true));
    expect(await s.getItem(key: k), isNull, reason: 'فشل مغلق: لا مُثبِّت لهذه المحاولة');
    expect((await SharedPreferences.getInstance()).getString(k), 'LEGACY', reason: 'النص القديم باقٍ لمحاولة تالية');
    // محاولة لاحقة بتخزين آمن يعمل تهاجر بنجاح
    final f2 = _Fake();
    expect(await SecurePkceStorage(secure: f2).getItem(key: k), 'LEGACY');
    expect(f2.m[k], 'LEGACY');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
  });

  test('secure value wins over legacy and a new write clears the legacy copy', () async {
    SharedPreferences.setMockInitialValues({k: 'OLD'});
    final f = _Fake()..m[k] = 'NEW';
    final s = SecurePkceStorage(secure: f);
    expect(await s.getItem(key: k), 'NEW');
    await s.setItem(key: k, value: 'NEWER');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
  });

  test('delete failure does not throw and still clears the SharedPreferences copy', () async {
    SharedPreferences.setMockInitialValues({k: 'OLD'});
    final s = SecurePkceStorage(secure: _Fake(failDelete: true));
    await s.removeItem(key: k);
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
  });

  test('main.dart wires the secure PKCE storage (removal falls back to the SharedPreferences default)', () {
    final src = File('lib/main.dart').readAsStringSync();
    expect(src, contains('pkceAsyncStorage: SecurePkceStorage()'));
  });
}
