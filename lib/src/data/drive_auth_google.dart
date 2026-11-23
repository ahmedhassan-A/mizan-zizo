import 'package:google_sign_in/google_sign_in.dart';

import 'drive_backup.dart';

/// بوابة مصادقة Google الحقيقية (google_sign_in v7) لنسخ Drive.
///
/// لا تُستدعى طالما kDriveBackupEnabled = false. تشغيلها الحقيقي ينتظر تهيئة
/// Google Cloud: مشروع بوضع Testing خاص، Drive API مفعّلة، عميل Android
/// (اسم الحزمة + SHA-1 لتوقيع البناء)، وعميل ويب يُمرَّر serverClientId هنا
/// عبر dart-define — لا مفاتيح في الكود.
class GoogleDriveAuthGateway implements DriveAuthGateway {
  GoogleDriveAuthGateway({this.serverClientId});

  final String? serverClientId;
  bool _initialized = false;

  /// معرّف عميل الويب من dart-define وقت البناء؛ فارغ = التهيئة لم تُجهَّز بعد.
  static const serverClientIdFromEnv = String.fromEnvironment('DRIVE_SERVER_CLIENT_ID');

  Future<void> _ensureInit() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    _initialized = true;
  }

  Future<GoogleSignInAccount?> _account({required bool interactive}) async {
    await _ensureInit();
    if (!interactive) {
      return GoogleSignIn.instance.attemptLightweightAuthentication();
    }
    return GoogleSignIn.instance.authenticate(scopeHint: const [kDriveAppDataScope]);
  }

  @override
  Future<String?> existingToken() async {
    final account = await _account(interactive: false);
    if (account == null) return null;
    final authz = await account.authorizationClient.authorizationForScopes(const [kDriveAppDataScope]);
    return authz?.accessToken;
  }

  @override
  Future<String?> requestToken() async {
    final existing = await existingToken();
    if (existing != null) return existing;
    try {
      final account = await _account(interactive: true);
      if (account == null) return null;
      final client = await account.authorizationClient.authorizeScopes(const [kDriveAppDataScope]);
      return client.accessToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }
}
