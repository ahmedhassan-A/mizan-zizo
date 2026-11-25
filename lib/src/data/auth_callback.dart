/// فحص رابط الاستعادة العميق قبل أن تتعامل معه حزمة supabase_flutter.
///
/// الخلفية: التطبيق يعمل بنمط PKCE (الافتراضي في gotrue)، وفيه يصل «code» فقط
/// ويُستبدل بجلسة عبر مُتحقق محفوظ على الجهاز، فالكود المسروق وحده لا ينفع.
/// لكن معالج الروابط الافتراضي يقبل أيضًا access_token/refresh_token خامًّا في
/// الاستعلام أو المقطع (implicit). رابط خبيث يحمل توكن حساب يملكه المهاجم كان
/// سيثبّت جلسة المهاجم داخل تطبيق الضحية (session fixation / login CSRF)،
/// والرابط نفسه قابل للاعتراض لأن المخطط مخصص وBROWSABLE.
///
/// القاعدة: نقبل فقط app.mizan.mizan://reset-callback ومعه code واحد لا غير،
/// ونرفض أي access_token أو refresh_token في الاستعلام أو المقطع، وأي كود
/// مكرر أو غامض (في الاستعلام والمقطع معًا). روابط الخطأ أو غير المطابقة
/// تُتجاهل كليًّا (لا جلسة ولا حدث passwordRecovery).
library;

bool isSafeAuthCallbackUri(Uri uri) {
  if (uri.scheme != 'app.mizan.mizan' || uri.host != 'reset-callback') return false;
  final qAll = uri.queryParametersAll;
  final frag = uri.hasFragment ? Uri.splitQueryString(uri.fragment) : const <String, String>{};
  const banned = ['access_token', 'refresh_token'];
  for (final b in banned) {
    if (qAll.containsKey(b) || frag.containsKey(b)) return false;
  }
  final qCodes = qAll['code'] ?? const <String>[];
  final fCode = frag['code'];
  final codes = [...qCodes, if (fCode != null) fCode];
  return codes.length == 1 && codes.single.isNotEmpty;
}
