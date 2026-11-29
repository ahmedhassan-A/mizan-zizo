import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/auth_callback.dart';

void main() {
  Uri u(String s) => Uri.parse(s);

  test('main.dart wires the hardened predicate into FlutterAuthClientOptions', () {
    final src = File('lib/main.dart').readAsStringSync();
    expect(src, contains('detectSessionInUriPredicate: guardedAuthCallbackPredicate'),
        reason: 'إزالة الفحص تعيد القبول الافتراضي للتوكنات الخام (تثبيت جلسة)؛ النسخة المسلّكة تضيف إبلاغ أخطاء الروابط');
  });

  group('accepted: PKCE code-only links to the app callback', () {
    test('code in query', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=abc123')), isTrue);
    });
    test('code in fragment (SDK rewrites fragment to query internally)', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://reset-callback#code=abc123')), isTrue);
    });
  });

  group('login-callback (Google sign-in / signup confirm) is accepted with a single PKCE code', () {
    test('code in query is safe', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://login-callback?code=abc123')), isTrue);
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://login-callback?code=abc123')), AuthCallbackKind.safeCode);
    });
    test('raw tokens on login-callback are still rejected', () {
      expect(isSafeAuthCallbackUri(u('app.mizan.mizan://login-callback#access_token=a&refresh_token=b')), isFalse);
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://login-callback#access_token=a&refresh_token=b')), AuthCallbackKind.unsafe);
    });
    test('other hosts are still not ours', () {
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://evil?code=abc')), AuthCallbackKind.notOurs);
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

  group('classification: error links surface to the user, unsafe links stay silent', () {
    test('expired/used link (error params) is a user-facing errorLink, still not accepted', () {
      final uri = u('app.mizan.mizan://reset-callback?error=access_denied&error_code=otp_expired');
      expect(classifyAuthCallbackUri(uri), AuthCallbackKind.errorLink);
      expect(guardedAuthCallbackPredicate(uri), isFalse);
    });
    test('error params in fragment', () {
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://reset-callback#error=access_denied&error_code=otp_expired')), AuthCallbackKind.errorLink);
    });
    test('bare callback without code is treated as a failed recovery attempt (user-facing)', () {
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://reset-callback')), AuthCallbackKind.errorLink);
    });
    test('implicit-token attack stays a silent unsafe rejection (no retry prompt)', () {
      final uri = u('app.mizan.mizan://reset-callback#access_token=a&refresh_token=b&type=recovery');
      expect(classifyAuthCallbackUri(uri), AuthCallbackKind.unsafe);
    });
    test('ambiguous duplicate code stays unsafe, not a retryable error', () {
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=a&code=b')), AuthCallbackKind.unsafe);
    });
    test('valid PKCE code classifies safeCode', () {
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://reset-callback?code=abc123')), AuthCallbackKind.safeCode);
    });
    test('unrelated app link is notOurs and never emits an error event', () {
      expect(classifyAuthCallbackUri(u('app.mizan.mizan://other-path?x=1')), AuthCallbackKind.notOurs);
    });
    test('guarded predicate emits exactly one error event for an error link', () async {
      final events = recoveryLinkErrorEvents.first;
      expect(guardedAuthCallbackPredicate(u('app.mizan.mizan://reset-callback?error_code=otp_expired')), isFalse);
      await events;
    });
    test('guarded predicate stays silent for unsafe and safe links', () async {
      var fired = 0;
      final sub = recoveryLinkErrorEvents.listen((_) => fired++);
      addTearDown(sub.cancel);
      guardedAuthCallbackPredicate(u('app.mizan.mizan://reset-callback#access_token=a&refresh_token=b'));
      guardedAuthCallbackPredicate(u('app.mizan.mizan://reset-callback?code=abc'));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fired, 0);
    });
    test('main.dart wires the guarded predicate (error surfacing + token rejection)', () {
      final src = File('lib/main.dart').readAsStringSync();
      expect(src, contains('detectSessionInUriPredicate: guardedAuthCallbackPredicate'));
    });
    test('app.dart listens for recovery link errors and offers a new-link route', () {
      final src = File('lib/src/app.dart').readAsStringSync();
      expect(src, contains('recoveryLinkErrorProvider'));
      expect(src, contains('/forgot-password'));
    });
  });

    test('malformed percent-encoded fragment parses as unsafe, never throws', () {
      final uri = u('app.mizan.mizan://reset-callback#code=abc%E0%A4%A');
      expect(() => classifyAuthCallbackUri(uri), returnsNormally);
      expect(classifyAuthCallbackUri(uri), AuthCallbackKind.unsafe);
      expect(guardedAuthCallbackPredicate(uri), isFalse);
    });
    test('error event before any listener is buffered and delivered to the first listener (cold start)', () async {
      guardedAuthCallbackPredicate(u('app.mizan.mizan://reset-callback?error_code=otp_expired'));
      // لم يوجد مستمع وقت الحدث؛ أول مشترك يستلمه رغم ذلك.
      await recoveryLinkErrorEvents.first;
    });
}

// ملاحق مراجعة 114: متانة التحليل وبقاء حدث التشغيل البارد.
