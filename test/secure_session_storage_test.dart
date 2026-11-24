import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/secure_session_storage.dart';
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
  test('key formula matches supabase_flutter default', () {
    expect(supabaseSessionKey('https://lbonmgjnmdqcfabdregt.supabase.co'), 'sb-lbonmgjnmdqcfabdregt-auth-token');
  });
  test('failed persist of rotated session: memory only, stale legacy removed, next launch has none', () async {
    SharedPreferences.setMockInitialValues({k: 'OLD'});
    final f = _Fake(failWrite: true);
    final s = SecureSessionStorage(persistSessionKey: k, secure: f);
    await s.initialize(); // migration write fails, serves OLD from memory
    await s.persistSession('ROTATED'); // write fails
    expect(await s.accessToken(), 'ROTATED');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
    final s2 = SecureSessionStorage(persistSessionKey: k, secure: _Fake());
    await s2.initialize();
    expect(await s2.accessToken(), isNull);
  });
  test('persist success after failed migration clears memory and stores rotated value', () async {
    SharedPreferences.setMockInitialValues({k: 'OLD'});
    final f = _Fake();
    final s = SecureSessionStorage(persistSessionKey: k, secure: f);
    await s.persistSession('NEW');
    expect(f.m[k], 'NEW');
    expect(await s.accessToken(), 'NEW');
    expect((await SharedPreferences.getInstance()).containsKey(k), isFalse);
  });
  test('failed delete on sign-out: durable signout, next launch has no session and retries delete', () async {
    SharedPreferences.setMockInitialValues({});
    final f = _Fake(failDelete: true)..m[k] = 'S';
    final s = SecureSessionStorage(persistSessionKey: k, secure: f);
    await s.removePersistedSession();
    expect(await s.accessToken(), isNull);
    final f2 = _Fake()..m[k] = 'S'; // same store, delete now works
    final s2 = SecureSessionStorage(persistSessionKey: k, secure: f2);
    expect(await s2.accessToken(), isNull); // before initialize
    await s2.initialize();
    expect(f2.m.containsKey(k), isFalse);
    expect(await s2.accessToken(), isNull);
    await s2.persistSession('AGAIN');
    expect(await s2.accessToken(), 'AGAIN');
  });
  test('failed rotation write also deletes the OLD secure token (next launch has none)', () async {
    SharedPreferences.setMockInitialValues({});
    final f = _Fake()..m[k] = 'OLD';
    final s = SecureSessionStorage(persistSessionKey: k, secure: _FailWriteOnly(f));
    await s.persistSession('ROTATED');
    expect(await s.accessToken(), 'ROTATED');
    expect(f.m.containsKey(k), isFalse);
    final s2 = SecureSessionStorage(persistSessionKey: k, secure: f);
    await s2.initialize();
    expect(await s2.accessToken(), isNull);
  });
  test('failed rotation write and failed delete: marker hides OLD next launch, fresh memory still served now', () async {
    SharedPreferences.setMockInitialValues({});
    final f = _Fake(failWrite: true, failDelete: true)..m[k] = 'OLD';
    final s = SecureSessionStorage(persistSessionKey: k, secure: f);
    await s.persistSession('ROTATED');
    expect(await s.accessToken(), 'ROTATED');
    final s2 = SecureSessionStorage(persistSessionKey: k, secure: _Fake()..m[k] = 'OLD');
    expect(await s2.accessToken(), isNull);
  });
  test('fresh login with pending signout marker and failed secure write keeps the new memory session', () async {
    SharedPreferences.setMockInitialValues({'$k.signout_pending': true});
    final s = SecureSessionStorage(persistSessionKey: k, secure: _Fake(failWrite: true, failDelete: true));
    await s.persistSession('FRESH');
    expect(await s.accessToken(), 'FRESH');
  });
}

class _FailWriteOnly extends _Fake {
  _FailWriteOnly(this.inner) : super(failWrite: true);
  final _Fake inner;
  @override
  Future<String?> read({required String key, iOptions, aOptions, lOptions, webOptions, mOptions, wOptions}) => inner.read(key: key);
  @override
  Future<void> delete({required String key, iOptions, aOptions, lOptions, webOptions, mOptions, wOptions}) => inner.delete(key: key);
}
