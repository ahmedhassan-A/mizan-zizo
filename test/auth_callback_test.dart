import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_callback.dart';

void main() {
  Uri u(String s) => Uri.parse(s);

  test('main.dart wires the hardened predicate into FlutterAuthClientOptions', () {
    final src = File('lib/main.dart').readAsStringSync();
    expect(src, contains('detectSessionInUriPredicate: isSafeAuthCallbackUri'),
        reason: 'إزالة الفحص تعيد القبول الافتراضي للتوكنات الخام (تثبيت جلسة)');
  });

  group('accepted: PKCE code-only links to the app callback', () {
    test('code in query', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=abc123')), isTrue);
    });
    test('code in fragment (SDK rewrites fragment to query internally)', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback#code=abc123')), isTrue);
    });
  });

  group('rejected: implicit-token fixation attempts', () {
    test('recovery tokens in fragment (the reported attack)', () {
      expect(
        isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback#access_token=a&refresh_token=b&expires_in=3600&token_type=bearer&type=recovery')),
        isFalse,
      );
    });
    test('access_token in query', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?access_token=a&type=recovery')), isFalse);
    });
    test('refresh_token in fragment without access_token', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback#refresh_token=b')), isFalse);
    });
    test('code plus token mixed (query code, fragment token)', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=abc#access_token=a')), isFalse);
    });
    test('token in query, code in fragment mixed', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?access_token=a#code=abc')), isFalse);
    });
  });

  group('rejected: ambiguous or wrong destination', () {
    test('no code at all', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback')), isFalse);
    });
    test('empty code', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=')), isFalse);
    });
    test('duplicate code in query', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=a&code=b')), isFalse);
    });
    test('code in both query and fragment', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=a#code=b')), isFalse);
    });
    test('wrong host', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://evil-callback?code=a')), isFalse);
    });
    test('wrong scheme', () {
      expect(isSafeAuthCallbackUri(u('https://app.mizan.mizan/reset-callback?code=a')), isFalse);
    });
    test('error link is ignored entirely', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?error=access_denied&error_code=otp_expired')), isFalse);
    });
  });
}
