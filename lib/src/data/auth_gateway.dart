import 'google_id_token.dart';
import '../core/ui_lang.dart';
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

/// وجهة رابط الاسترجاع: لازم تتضاف في Redirect URLs في لوحة Supabase، ومخطط الرابط مسجل في
/// AndroidManifest.xml (iOS Info.plist لسه). رجوع الرابط للتطبيق نفسه لم يُجرَّب على جهاز.
const kRecoveryRedirect = 'app.mizan.mizan://reset-callback';

/// وجهة رجوع تسجيل الدخول بجوجل: لازم تتضاف في Redirect URLs في لوحة Supabase، ومسجلة في AndroidManifest.xml.
const kOAuthRedirect = 'app.mizan.mizan://login-callback';

/// تسجيل الدخول بجوجل عبر Supabase (متصفح خارجي ثم رجوع بالرابط). غير مفعّل على الخادم حتى
/// يفعّله المالك (عميل OAuth في Google Cloud + مزوّد Google في Supabase)؛ لا يعمل بدونهما.
abstract class OAuthSignIn {
  /// يفتح صفحة جوجل. الجلسة تصل لاحقًا عبر [AuthGateway.changes] لما يرجع الرابط.
  Future<void> signInWithGoogle();

  /// فيسبوك بنفس الأسلوب. نطلب `public_profile,email` فقط (أكتر من كده يحتاج مراجعة من Meta).
  Future<void> signInWithFacebook();
}

/// استرجاع كلمة السر بكود يوصل بالإيميل: الكود (٦ أرقام عادةً) + كلمة السر الجديدة. يتحقق الخادم من الكود
/// (verifyOTP type=recovery) فتتأسس جلسة، ثم نغيّر كلمة السر. قالب إيميل الاسترجاع في Supabase لازم يحتوي {{ .Token }}.
abstract class RecoveryCodeAuth {
  Future<AuthIdentity> resetWithCode(String email, String code, String newPassword);
}

abstract class AuthGateway {
  AuthIdentity? get current;
  Stream<AuthIdentity?> get changes;
  Future<AuthIdentity> signIn(String email, String password);
  Future<SignUpOutcome> signUp(String email, String password);
  Future<void> signOut();
  Future<void> sendPasswordReset(String email);

  /// يطلق حدثًا لما يفتح المستخدم رابط الاسترجاع من الإيميل ويتأسس منه جلسة استرجاع.
  Stream<void> get passwordRecovery;

  /// يغيّر كلمة السر لجلسة الاسترجاع الحالية (بعد فتح الرابط). يعيد الهوية.
  Future<AuthIdentity> updatePassword(String newPassword);
}

/// حذف الحساب نهائيًّا من الخادم: حساب المستخدم الحالي فقط (لا معرّف يُمرَّر).
/// يعتمد على دالة قاعدة البيانات `delete_my_account` (مسودة 0007، غير مطبقة بعد)
/// — لا مفتاح خدمة في التطبيق.
abstract class AccountDeleter {
  Future<void> deleteMyAccount();
}

class SupabaseAuthGateway implements AuthGateway, AccountDeleter, OAuthSignIn, RecoveryCodeAuth {
  SupabaseAuthGateway(this._client, {this.googleIdToken});
  final SupabaseClient _client;

  /// لو موجود: دخول جوجل الأصلي (نافذة حسابات الجهاز) ثم signInWithIdToken. لو null: طريقة المتصفح.
  final GoogleIdTokenSource? googleIdToken;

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
      if (id == null) throw AuthFailure(tr('تعذر تسجيل الدخول', 'Could not sign in'));
      return id;
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<SignUpOutcome> signUp(String email, String password) async {
    try {
      final r = await _client.auth.signUp(email: email, password: password, emailRedirectTo: kOAuthRedirect);
      final hasSession = r.session != null;
      return SignUpOutcome(identity: hasSession ? _id(r.user) : null, needsEmailConfirmation: !hasSession);
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> signInWithGoogle() async {
    final src = googleIdToken;
    if (src != null) {
      try {
        final idToken = await src();
        if (idToken == null) return; // المستخدم لغى
        await _client.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: idToken);
        return;
      } on AuthException catch (e) {
        _fail(e);
      }
    }
    try {
      final ok = await _client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: kOAuthRedirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!ok) throw AuthFailure(tr('تعذر فتح صفحة جوجل', 'Could not open the Google page'), code: 'oauth_launch_failed');
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> signInWithFacebook() async {
    try {
      final ok = await _client.auth.signInWithOAuth(
        OAuthProvider.facebook,
        redirectTo: kOAuthRedirect,
        scopes: 'public_profile,email',
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!ok) throw AuthFailure(tr('تعذر فتح صفحة فيسبوك', 'Could not open the Facebook page'), code: 'oauth_launch_failed');
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> deleteMyAccount() async {
    try {
      await _client.rpc('delete_my_account');
    } on PostgrestException catch (e) {
      throw AuthFailure(e.message, code: e.code);
    }
    // الحساب اتمسح من الخادم؛ ننهي الجلسة المحلية (قد يفشل لأن الجلسة ماتت، وده سليم).
    try {
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(email, redirectTo: kRecoveryRedirect);
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Future<AuthIdentity> resetWithCode(String email, String code, String newPassword) async {
    try {
      final r = await _client.auth.verifyOTP(email: email, token: code, type: OtpType.recovery);
      if (r.session == null) throw AuthFailure(tr('الكود غلط أو منتهي', 'The code is wrong or expired'), code: 'otp_invalid');
      final u = await _client.auth.updateUser(UserAttributes(password: newPassword));
      final id = _id(u.user);
      if (id == null) throw AuthFailure(tr('تعذر تغيير كلمة السر', 'Could not change the password'));
      return id;
    } on AuthException catch (e) {
      _fail(e);
    }
  }

  @override
  Stream<void> get passwordRecovery =>
      _client.auth.onAuthStateChange.where((e) => e.event == AuthChangeEvent.passwordRecovery).map((_) {});

  @override
  Future<AuthIdentity> updatePassword(String newPassword) async {
    try {
      final u = await _client.auth.updateUser(UserAttributes(password: newPassword));
      final id = _id(u.user);
      if (id == null) throw AuthFailure(tr('تعذر تغيير كلمة السر', 'Could not change the password'));
      return id;
    } on AuthException catch (e) {
      _fail(e);
    }
  }
}
