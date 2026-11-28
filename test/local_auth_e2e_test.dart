// Opt-in end-to-end check of the emailed-code reset against a LOCAL Supabase Auth (GoTrue) + Mailpit.
// Runs only when LOCAL_GOTRUE_URL and LOCAL_MAILPIT_URL are set; skipped in the normal sweep. Synthetic accounts only.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<Map<String, dynamic>> _getJson(String url) async {
  final c = HttpClient();
  try {
    final r = await (await c.getUrl(Uri.parse(url))).close();
    return jsonDecode(await r.transform(utf8.decoder).join()) as Map<String, dynamic>;
  } finally {
    c.close();
  }
}

Future<String> _codeFor(String mailpit, String email) async {
  for (var i = 0; i < 20; i++) {
    final s = await _getJson('$mailpit/api/v1/search?query=${Uri.encodeQueryComponent('to:$email')}');
    final ms = (s['messages'] as List?) ?? const [];
    if (ms.isNotEmpty) {
      final m = await _getJson('$mailpit/api/v1/message/${ms.first['ID']}');
      final code = RegExp(r'Your code: (\d{6})').firstMatch(m['Text'] as String)?.group(1);
      if (code != null) return code;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  throw StateError('no code email');
}

class _Mem extends GotrueAsyncStorage {
  final m = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => m[key];
  @override
  Future<void> setItem({required String key, required String value}) async => m[key] = value;
  @override
  Future<void> removeItem({required String key}) async => m.remove(key);
}

SupabaseAuthGateway _gw(String url) => SupabaseAuthGateway(
    SupabaseClient(url, 'anon-local', authOptions: AuthClientOptions(autoRefreshToken: false, pkceAsyncStorage: _Mem())));

void main() {
  final url = Platform.environment['LOCAL_GOTRUE_URL'];
  final mp = Platform.environment['LOCAL_MAILPIT_URL'];
  final skip = url == null || mp == null ? 'set LOCAL_GOTRUE_URL and LOCAL_MAILPIT_URL' : null;

  test('emailed code resets the password through the real gateway', () async {
    HttpOverrides.global = null;
    final email = 'e2e${DateTime.now().millisecondsSinceEpoch}@mizan-test.invalid';
    const oldPw = 'OldPass-12345', newPw = 'NewPass-67890';
    await _gw(url!).signUp(email, oldPw);
    final g = _gw(url);
    await g.sendPasswordReset(email);
    final code = await _codeFor(mp!, email);
    // wrong code is rejected and changes nothing
    await expectLater(g.resetWithCode(email, '000000', newPw), throwsA(isA<AuthFailure>()));
    await expectLater(_gw(url).signIn(email, newPw), throwsA(isA<AuthFailure>()));
    // right code changes the password and signs in
    final id = await g.resetWithCode(email, code, newPw);
    expect(id.email, email);
    expect((await _gw(url).signIn(email, newPw)).email, email);
    await expectLater(_gw(url).signIn(email, oldPw), throwsA(isA<AuthFailure>()));
    // the code is single use
    await expectLater(_gw(url).resetWithCode(email, code, 'Third-11111'), throwsA(isA<AuthFailure>()));
  }, skip: skip, timeout: const Timeout(Duration(seconds: 60)));
}
