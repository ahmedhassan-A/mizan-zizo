import 'package:supabase_flutter/supabase_flutter.dart';

/// هوية مصادَقة فعلًا: المعرّف الثابت للمستخدم من الخادم (مش الإيميل).
class AuthIdentity {
  const AuthIdentity({required this.userId, this.email});
  final String userId;
  final String? email;
}

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.code});
  final String message;
  final String? code;
  @override
  String toString() => message;
}

/// نتيجة التسجيل: الحساب ممكن يحتاج تأكيد إيميل قبل أي جلسة.
class SignUpOutcome {
  const SignUpOutcome({this.identity, required this.needsEmailConfirmation});
  final AuthIdentity? identity;
  final bool needsEmailConfirmation;
}

abstract class AuthGateway {
  AuthIdentity? get current;
  Stream<AuthIdentity?> get changes;
  Future<AuthIdentity> signIn(String email, String password);
  Future<SignUpOutcome> signUp(String email, String password);
  Future<void> signOut();
  Future<void> sendPasswordReset(String email);

  /// يكمل الاسترجاع داخل التطبيق: رمز الإيميل (OTP) ثم كلمة سر جديدة. يعيد الهوية المصادَقة.
  Future<AuthIdentity> completePasswordReset({required String email, required String code, required String newPassword});
}

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._client);
  final SupabaseClient _client;

  static AuthIdentity? _id(User? u) => u == null ? null : AuthIdentity(userId: u.id, email: u.email);

  @override
  AuthIdentity? get current => _id(_client.auth.currentUser);

  @override
  Stream<AuthIdentity?> get changes =>
      _client.auth.onAuthStateChange.map((e) => _id(e.session?.user));

  Never _fail(AuthException e) => throw AuthFailure(e.message, code: e.code);

  @override
  Future<AuthIdentity> signIn(String email, String password) async {
    try {
      final r = await _client.auth.signInWithPassword(email: email, password: password);
      final id = _id(r.user);
      if (id == null) throw const AuthFailure('تعذر تسجيل الدخول');
      return id;
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<SignUpOutcome> signUp(String email, String password) async {
    try {
      final r = await _client.auth.signUp(email: email, password: password);
      final hasSession = r.session != null;
      return SignUpOutcome(identity: hasSession ? _id(r.user) : null, needsEmailConfirmation: !hasSession);
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email);
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<AuthIdentity> completePasswordReset({required String email, required String code, required String newPassword}) async {
    try {
      final v = await _client.auth.verifyOTP(type: OtpType.recovery, email: email, token: code);
      if (v.user == null) throw const AuthFailure('الرمز غير صحيح');
      try {
        final u = await _client.auth.updateUser(UserAttributes(password: newPassword));
        final id = _id(u.user);
        if (id == null) throw const AuthFailure('تعذر تغيير كلمة السر');
        return id;
      } catch (_) {
        // الرمز نجح لكن تغيير الكلمة فشل: لا نترك جلسة استرجاع مفتوحة.
        await _client.auth.signOut();
        rethrow;
      }
    } on AuthException catch (e) {
      _fail(e);
    }
  }
}
