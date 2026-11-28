import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui_lang.dart';
import 'auth_callback.dart';
import 'auth_gateway.dart';

/// حالة الحساب. وضع الضيف هو الافتراضي (19.1).
/// الربط الفعلي بسوبا بيز ينتظر إنشاء المشروع بموافقة المالك — لا مصادقة مفبركة.
enum AuthStatus { guest, pendingSetup, signedIn }

class AuthState {
  const AuthState({this.status = AuthStatus.guest, this.email, this.userId});

  final AuthStatus status;
  final String? email;

  /// المعرّف الثابت للمستخدم من الخادم؛ هو أساس نطاق المالك.
  final String? userId;

  bool get isGuest => status != AuthStatus.signedIn;
}

/// البوابة الفعلية؛ null لو سوبا بيز مش مهيأ (بناء بدون dart-define).
final authGatewayProvider = Provider<AuthGateway?>((ref) => null);

/// حذف الحساب؛ null لو غير متاح في البناء (لا زر حذف بلا مسار فعلي).
/// مفتاح إظهار «حذف الحساب»: مطفأ عمدًا (قرار إظهار إجراء مدمّر للمستخدم، ولم يُجرَّب حذف فعلي).
/// حالة الخادم (قراءة حيّة للتعريف فقط، 25 نوفمبر): الدالة delete_my_account موجودة بنسخة 0019
/// (security definer، search_path فارغ، تنفيذ لـauthenticated فقط). لم يتحقق: من طبّقها ومتى،
/// ولا سلوكها الفعلي. الترحيل 0007 مسودة قديمة (ترويسته «لم يُطبَّق» لم تعد دقيقة).
final accountDeletionEnabledProvider = Provider<bool>((ref) => false);

final accountDeleterProvider = Provider<AccountDeleter?>((ref) => null);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    final g = ref.watch(authGatewayProvider);
    if (g == null) return const AuthState();
    final sub = g.changes.listen((id) => state = _from(id));
    ref.onDispose(sub.cancel);
    return _from(g.current);
  }

  static AuthState _from(AuthIdentity? id) => id == null
      ? const AuthState()
      : AuthState(status: AuthStatus.signedIn, email: id.email, userId: id.userId);

  bool get isConfigured => ref.read(authGatewayProvider) != null;

  AuthGateway get _g {
    final g = ref.read(authGatewayProvider);
    if (g == null) throw AuthFailure(tr('الحسابات مش متفعلة في النسخة دي', 'Accounts are not enabled in this version'));
    return g;
  }

  Future<void> signIn(String email, String password) async {
    state = _from(await _g.signIn(email.trim(), password));
  }

  /// true لو لازم تأكيد الإيميل قبل الدخول.
  Future<bool> signUp(String email, String password) async {
    final o = await _g.signUp(email.trim(), password);
    if (o.identity != null) state = _from(o.identity);
    return o.needsEmailConfirmation;
  }

  /// هل البناء يقدر يبدأ دخول جوجل (بوابة Supabase فقط؛ الخادم لازم يكون مفعّل المزوّد).
  bool get googleAvailable => ref.read(authGatewayProvider) is OAuthSignIn;

  /// مقفول افتراضيًّا: زرار فيسبوك يظهر فقط مع `--dart-define=FACEBOOK_LOGIN=true` بعد ما المالك يجهّز تطبيق Meta
  /// ويفعّل المزوّد في Supabase (غير كده الضغط عليه يفشل عند الخادم).
  bool get facebookAvailable => ref.read(facebookLoginProvider) && ref.read(authGatewayProvider) is OAuthSignIn;

  Future<void> signInWithFacebook() async {
    final g = _g;
    if (g is! OAuthSignIn) throw AuthFailure(tr('الدخول بفيسبوك مش متاح في النسخة دي', 'Facebook sign-in is not available in this version'), code: 'oauth_unavailable');
    await (g as OAuthSignIn).signInWithFacebook();
  }

  Future<void> signInWithGoogle() async {
    final g = _g;
    if (g is! OAuthSignIn) throw AuthFailure(tr('الدخول بجوجل مش متاح في النسخة دي', 'Google sign-in is not available in this version'), code: 'oauth_unavailable');
    await (g as OAuthSignIn).signInWithGoogle();
  }

  Future<void> _runSignOutHooks() async {
    for (final h in ref.read(signOutHooksProvider)) {
      try {
        await h().timeout(const Duration(seconds: 6));
      } catch (_) {}
    }
  }

  Future<void> signOut() async {
    await _runSignOutHooks();
    await _g.signOut();
    state = const AuthState();
  }

  /// حذف نهائي للحساب على الخادم. عند الفشل يرمي ويبقى المستخدم داخلًا بلا تغيير
  /// (لا نفترض أن الحذف تم). عند النجاح يرجع الضيف.
  /// نعيد التحقق بكلمة السر أولًا؛ لو غلط نرمي ولا يُحذف شيء.
  Future<void> deleteAccount(String password) async {
    final d = ref.read(accountDeleterProvider);
    if (d == null) throw AuthFailure(tr('حذف الحساب مش متاح في النسخة دي', 'Account deletion is not available in this version'));
    final email = state.email;
    if (email == null || password.isEmpty) throw AuthFailure(tr('اكتب كلمة السر عشان نتأكد إنه إنت', 'Enter your password so we can confirm it is you'));
    await _g.signIn(email, password);
    // الحذف أولًا: لو فشل يبقى المستخدم داخلًا وكل شيء (علامة الإشعارات، صفوف الجهاز) كما هو. التنظيف بعد نجاح الحذف فقط.
    await d.deleteMyAccount();
    await _runSignOutHooks();
    // الجلسة المحلية تُمسح صراحة بعد حذف الخادم (لا نعتمد على فشل التجديد لاحقًا). فشل الطلب هنا لا يمنع الخروج.
    try {
      await _g.signOut();
    } catch (_) {}
    state = const AuthState();
  }

  /// هل البناء يقدر يسترجع كلمة السر بكود الإيميل (بوابة Supabase فقط).
  /// مقفول افتراضيًّا: قالب إيميل الاسترجاع الافتراضي في Supabase (الخطة المجانية بلا SMTP خاص) فيه رابط فقط
  /// بلا كود، فنفتح الكود فقط لما تتفعّل البوابة (`--dart-define=RECOVERY_BY_CODE=true`) بعد إعداد SMTP وقالب فيه {{ .Token }}.
  bool get codeResetAvailable => ref.read(recoveryByCodeProvider) && ref.read(authGatewayProvider) is RecoveryCodeAuth;

  /// كود الإيميل + كلمة سر جديدة؛ عند النجاح يبقى المستخدم داخلًا.
  Future<void> resetWithCode(String email, String code, String newPassword) async {
    final g = _g;
    if (g is! RecoveryCodeAuth) throw AuthFailure(tr('الاسترجاع بالكود مش متاح في النسخة دي', 'Code recovery is not available in this version'), code: 'code_unavailable');
    state = _from(await (g as RecoveryCodeAuth).resetWithCode(email.trim(), code.trim(), newPassword));
  }

  Future<void> sendReset(String email) => _g.sendPasswordReset(email.trim());

  /// كلمة سر جديدة لجلسة الاسترجاع (بعد فتح الرابط)؛ عند النجاح يبقى المستخدم داخلًا.
  Future<void> setNewPassword(String newPassword) async {
    state = _from(await _g.updatePassword(newPassword));
  }
}

/// خطافات تعمل قبل الخروج/الحذف وما زالت الجلسة قائمة (مثل إزالة توكن الإشعارات). أفضل جهد.
final signOutHooksProvider = Provider<List<Future<void> Function()>>((ref) => const []);

final facebookLoginProvider = Provider<bool>((ref) => const bool.fromEnvironment('FACEBOOK_LOGIN'));

final recoveryByCodeProvider = Provider<bool>((ref) => const bool.fromEnvironment('RECOVERY_BY_CODE'));

final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

/// تذكير الدخول لا يتكرر في نفس الجلسة بعد تخطيه (19.1 توجيه المالك).
class LoginReminderDismissed extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  void dismiss(String reasonKey) => state = {...state, reasonKey};
}

final loginReminderDismissedProvider =
    NotifierProvider<LoginReminderDismissed, Set<String>>(LoginReminderDismissed.new);

/// نطاق المالك المحلي: «local» للضيف، و`u:<معرّف المستخدم>` بعد دخول فعلي (مش الإيميل).
/// لا محاكاة دخول — يتبع authProvider كما هو.
final currentOwnerProvider = Provider<String>((ref) {
  final auth = ref.watch(authProvider);
  return auth.status == AuthStatus.signedIn && auth.userId != null ? 'u:${auth.userId}' : 'local';
});

/// سجل الزكاة بيانات شخصية: لا يُكتب في وضع الضيف (قاعدة الضيف في 19.x).
final isSignedInForRecords = Provider<bool>((ref) => !ref.watch(authProvider).isGuest);

/// يطلق عند فتح رابط الاسترجاع (جلسة استرجاع جاهزة)؛ التطبيق يفتح شاشة كلمة السر الجديدة.
final passwordRecoveryProvider = StreamProvider<void>((ref) {
  final g = ref.watch(authGatewayProvider);
  return g == null ? const Stream<void>.empty() : g.passwordRecovery;
});

/// يطلق عند فتح رابط استرجاع فاشل (منتهي/مستعمل) ليعرض التطبيق رسالة بدل التجاهل الصامت.
final recoveryLinkErrorProvider = StreamProvider<void>((ref) => recoveryLinkErrorEvents);
