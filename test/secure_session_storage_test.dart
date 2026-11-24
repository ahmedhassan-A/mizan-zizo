import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/secure_session_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Fake extends FlutterSecureStorage {
  _Fake({this.failRead = false, this.failWrite = false});
  final Map<String, String> m = {};
  final bool failRead, failWrite;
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
  Future<void> delete({required String key, iOptions, aOptions, lOptions, webOptions, mOptions, wOptions}) async => m.remove(key);
}

void main() {
  const k = 'sb-x-auth-token';
  test('legacy SharedPreferences session migrates once and is removed', () async {
    SharedPreferences.setMockInitialValues({k: 'LEGACY'});
    final f = _Fake();
    final s = SecureSessionStorage(persistSessionKey: k, secure: f);
    await s.initialize();
    expect(await s.accessToken(), 'LEGACY');
    expect(f.m[k], 'LEGACY');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
  });
  test('persist and remove go to secure storage only', () async {
    SharedPreferences.setMockInitialValues({});
    final f = _Fake();
    final s = SecureSessionStorage(persistSessionKey: k, secure: f);
    await s.initialize();
    await s.persistSession('S');
    expect(f.m[k], 'S');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
    await s.removePersistedSession();
    expect(await s.hasAccessToken(), isFalse);
  });
  test('failed secure read means no session, no crash', () async {
    SharedPreferences.setMockInitialValues({});
    final s = SecureSessionStorage(persistSessionKey: k, secure: _Fake(failRead: true));
    await s.initialize();
    expect(await s.accessToken(), isNull);
  });
  test('failed migration write keeps legacy session and does not delete it', () async {
    SharedPreferences.setMockInitialValues({k: 'LEGACY'});
    final s = SecureSessionStorage(persistSessionKey: k, secure: _Fake(failWrite: true));
    await s.initialize();
    expect(await s.accessToken(), 'LEGACY');
    expect((await SharedPreferences.getInstance()).getString(k), 'LEGACY');
  });
}
