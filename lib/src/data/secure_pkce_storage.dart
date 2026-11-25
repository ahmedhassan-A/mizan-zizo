import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// تخزين مُثبِّت PKCE (code verifier) في Keystore بدل SharedPreferences (الافتراضي في supabase_flutter).
/// المُثبِّت سرّ قصير العمر يربط رابط الاستعادة بالجهاز الذي طلبه؛ تسريبه من نسخة احتياطية أو ملف التفضيلات
/// يضعف هذا الربط. هذا الصنف يغلق هذا البند بالمصدر فقط؛ سلوكه على جهاز حقيقي غير مُتحقَّق منه.
/// - فشل الكتابة يُرمى (لا يُرسل طلب بتحدٍّ لا يمكن إكماله لاحقًا): فشل مغلق مع خطأ عام للمستخدم.
/// - فشل القراءة = لا مُثبِّت (تفشل عملية التبديل ويعيد المستخدم الطلب): فشل مغلق، لا انهيار.
/// - مُثبِّت قديم في SharedPreferences (من نسخة سابقة وفي رابط لم يُستهلك) يُهاجر إلى التخزين الآمن عند أول قراءة
///   قبل حذف النص القديم، فيبقى متاحًا لإعادة المحاولة لو فشل التبديل مؤقتًا، حتى ينجح التبديل (removeItem).
///   فشل كتابة الهجرة يفشل مغلقًا (لا مُثبِّت لهذه المحاولة) مع بقاء النص القديم لمحاولة هجرة تالية،
///   ولا تُنشأ أي نسخة نصية جديدة. هذا حافة ترقية/رابط معلّق فقط، لا كسر لكل المستخدمين.
/// - فشل الحذف لا يرمي (يُكرَّر الحذف عند الكتابة التالية)، والنسخة القديمة في SharedPreferences تُحذف دائمًا.
class SecurePkceStorage extends GotrueAsyncStorage {
  SecurePkceStorage({FlutterSecureStorage? secure}) : _secure = secure ?? const FlutterSecureStorage();

  final FlutterSecureStorage _secure;

  @override
  Future<String?> getItem({required String key}) async {
    try {
      final v = await _secure.read(key: key);
      if (v != null) return v;
    } catch (_) {
      return null;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(key);
      if (legacy == null) return null;
      // الهجرة قبل حذف النص: الكتابة الآمنة أولًا ثم حذف النسخة القديمة، فلا يضيع المُثبِّت مع تبادل فاشل مؤقتًا.
      try {
        await _secure.write(key: key, value: legacy);
      } catch (_) {
        return null; // فشل مغلق: النص القديم يبقى لمحاولة الهجرة التالية ولا نسخة نصية جديدة
      }
      try {
        await prefs.remove(key);
      } catch (_) {} // يُعاد الحذف عند الكتابة/الحذف التالي؛ النسخة الآمنة موجودة
      return legacy;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    await _secure.write(key: key, value: value); // يرمي عند الفشل عمدًا
    try {
      await (await SharedPreferences.getInstance()).remove(key);
    } catch (_) {}
  }

  @override
  Future<void> removeItem({required String key}) async {
    try {
      await (await SharedPreferences.getInstance()).remove(key);
    } catch (_) {}
    try {
      await _secure.delete(key: key);
    } catch (_) {}
  }
}
