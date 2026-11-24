import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// تخزين جلسة Supabase في Keystore (flutter_secure_storage) بدل SharedPreferences.
/// - جلسة قديمة في SharedPreferences تُنقل مرة واحدة ثم تُحذف من هناك (لا تسجيل خروج للمستخدم).
/// - لو التخزين الآمن فشل في القراءة: لا جلسة (تسجيل خروج هادئ)، لا انهيار.
/// - لو فشلت الكتابة أثناء النقل: تبقى النسخة القديمة ولا تُحذف (لا فقد جلسة).
/// لا يدّعي هذا الصنف تشفير النسخ الاحتياطية للجهاز؛ ذلك يخص إعدادات النظام.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({required this.persistSessionKey, FlutterSecureStorage? secure})
      : _secure = secure ?? const FlutterSecureStorage();

  final String persistSessionKey;
  final FlutterSecureStorage _secure;
  String? _legacyFallback;

  @override
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(persistSessionKey);
    if (legacy == null) return;
    try {
      final existing = await _secure.read(key: persistSessionKey);
      if (existing == null) await _secure.write(key: persistSessionKey, value: legacy);
      await prefs.remove(persistSessionKey);
    } catch (_) {
      _legacyFallback = legacy; // النقل فشل: نخدم القديم ولا نحذفه.
    }
  }

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<String?> accessToken() async {
    if (_legacyFallback != null) return _legacyFallback;
    try {
      return await _secure.read(key: persistSessionKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    _legacyFallback = null;
    await _secure.write(key: persistSessionKey, value: persistSessionString);
  }

  @override
  Future<void> removePersistedSession() async {
    _legacyFallback = null;
    try {
      await _secure.delete(key: persistSessionKey);
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(persistSessionKey);
  }
}
