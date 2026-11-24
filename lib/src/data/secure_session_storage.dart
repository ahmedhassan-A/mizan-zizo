import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// تخزين جلسة Supabase في Keystore (flutter_secure_storage) بدل SharedPreferences.
/// - جلسة قديمة في SharedPreferences تُنقل مرة واحدة ثم تُحذف من هناك (لا تسجيل خروج للمستخدم).
/// - لو التخزين الآمن فشل في القراءة: لا جلسة (تسجيل خروج هادئ)، لا انهيار.
/// - لو فشلت الكتابة أثناء النقل: تبقى النسخة القديمة ولا تُحذف (لا فقد جلسة).
/// - فشل كتابة جلسة مُدوَّرة: تبقى الجلسة الحالية في الذاكرة فقط، وتُحذف القيمة المحفوظة القديمة (أو علامة دائمة لو فشل الحذف)؛ الإطلاق التالي بلا جلسة.
/// - المتبقي: لو فشل النقل الأول، تبقى النسخة القديمة نصاً صريحاً حتى أول persist ناجح أو خروج (غير محدودة زمنياً)؛ وفشل كتابة/قراءة العلامة نفسها غير مختبر.
/// - فشل حذف الجلسة عند الخروج: علامة خروج دائمة في SharedPreferences تمنع إرجاع أي جلسة وتُعاد محاولة الحذف عند التشغيل.
/// لا يدّعي هذا الصنف تشفير النسخ الاحتياطية للجهاز؛ ذلك يخص إعدادات النظام.
/// نفس صيغة مفتاح supabase_flutter الافتراضي، لتطابق مفتاح الجلسة القديمة عند الترحيل.
String supabaseSessionKey(String url) => 'sb-${Uri.parse(url).host.split(".").first}-auth-token';

class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({required this.persistSessionKey, FlutterSecureStorage? secure})
      : _secure = secure ?? const FlutterSecureStorage();

  final String persistSessionKey;
  final FlutterSecureStorage _secure;
  String? _memory; // جلسة لم تُحفظ بنجاح (قديمة لم تُنقل، أو مُدوَّرة فشلت كتابتها)
  String get _signoutKey => '$persistSessionKey.signout_pending';

  @override
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_signoutKey) ?? false) {
      await prefs.remove(persistSessionKey);
      try {
        await _secure.delete(key: persistSessionKey);
        await prefs.remove(_signoutKey);
      } catch (_) {}
      return;
    }
    final legacy = prefs.getString(persistSessionKey);
    if (legacy == null) return;
    try {
      final existing = await _secure.read(key: persistSessionKey);
      if (existing == null) await _secure.write(key: persistSessionKey, value: legacy);
      await prefs.remove(persistSessionKey);
    } catch (_) {
      _memory = legacy; // النقل فشل: نخدم القديم ولا نحذفه.
    }
  }

  Future<bool> _signoutPending() async => (await SharedPreferences.getInstance()).getBool(_signoutKey) ?? false;

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<String?> accessToken() async {
    if (_memory != null) return _memory; // جلسة حية في هذه العملية تسبق علامة تخص القيمة المحفوظة القديمة
    if (await _signoutPending()) return null;
    try {
      return await _secure.read(key: persistSessionKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      await _secure.write(key: persistSessionKey, value: persistSessionString);
      _memory = null;
      await prefs.remove(_signoutKey);
    } catch (_) {
      // الجلسة المُدوَّرة تبقى في الذاكرة فقط. القيمة المحفوظة (توكن مُدوَّر وغير صالح) تُحذف،
      // ولو فشل الحذف تُسجَّل علامة دائمة حتى لا تُخدم في الإطلاق التالي.
      _memory = persistSessionString;
      try {
        await _secure.delete(key: persistSessionKey);
      } catch (_) {
        try {
          await prefs.setBool(_signoutKey, true);
        } catch (_) {}
      }
    }
    await prefs.remove(persistSessionKey);
  }

  @override
  Future<void> removePersistedSession() async {
    _memory = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(persistSessionKey);
    try {
      await _secure.delete(key: persistSessionKey);
      await prefs.remove(_signoutKey);
    } catch (_) {
      await prefs.setBool(_signoutKey, true);
    }
  }
}
