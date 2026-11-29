import 'package:google_sign_in/google_sign_in.dart';

/// معرّف عميل الويب (Google Cloud) من dart-define وقت البناء. فارغ = الدخول الأصلي غير مجهّز،
/// والتطبيق يرجع لطريقة المتصفح. لا مفاتيح في الكود.
const kGoogleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

/// يرجع idToken من حساب جوجل على الجهاز، أو null لو المستخدم لغى.
typedef GoogleIdTokenSource = Future<String?> Function();

/// المصدر الحقيقي (google_sign_in v7). يطلب الـ idToken فقط، بدون صلاحيات إضافية.
Future<String?> googleIdTokenFromDevice() async {
  await GoogleSignIn.instance.initialize(serverClientId: kGoogleWebClientId);
  try {
    final account = await GoogleSignIn.instance.authenticate();
    return account.authentication.idToken;
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled) return null;
    rethrow;
  }
}
