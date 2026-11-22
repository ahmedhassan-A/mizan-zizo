import 'package:flutter_riverpod/flutter_riverpod.dart';

/// حالة الحساب. وضع الضيف هو الافتراضي (19.1).
/// الربط الفعلي بسوبا بيز ينتظر إنشاء المشروع بموافقة المالك — لا مصادقة مفبركة.
enum AuthStatus { guest, pendingSetup, signedIn }

class AuthState {
  const AuthState({this.status = AuthStatus.guest, this.email});

  final AuthStatus status;
  final String? email;

  bool get isGuest => status != AuthStatus.signedIn;
}

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState();

  /// سيتم ربطه بسوبا بيز عند تجهيز المشروع. الآن يعلن أنه غير مهيأ بصدق.
  bool get isConfigured => false;
}

final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

/// تذكير الدخول لا يتكرر في نفس الجلسة بعد تخطيه (19.1 توجيه المالك).
class LoginReminderDismissed extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  void dismiss(String reasonKey) => state = {...state, reasonKey};
}

final loginReminderDismissedProvider =
    NotifierProvider<LoginReminderDismissed, Set<String>>(LoginReminderDismissed.new);

/// نطاق المالك المحلي: «local» للضيف، و`u:<email>` بعد دخول فعلي.
/// لا محاكاة دخول — يتبع authProvider كما هو.
final currentOwnerProvider = Provider<String>((ref) {
  final auth = ref.watch(authProvider);
  return auth.status == AuthStatus.signedIn && auth.email != null ? 'u:${auth.email}' : 'local';
});

/// سجل الزكاة بيانات شخصية: لا يُكتب في وضع الضيف (قاعدة الضيف في 19.x).
final isSignedInForRecords = Provider<bool>((ref) => !ref.watch(authProvider).isGuest);
