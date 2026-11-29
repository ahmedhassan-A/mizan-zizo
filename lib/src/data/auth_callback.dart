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

import 'dart:async';

/// تحليل مقطع الرابط بأمان: ترميز مشوّه (مثل % ناقصة) يعني رابطًا غير موثوق، لا استثناءً خارج SDK.
Map<String, String> _safeFragmentParams(Uri uri) {
  if (!uri.hasFragment) return const <String, String>{};
  try {
    return Uri.splitQueryString(uri.fragment);
  } on FormatException {
    return const <String, String>{'__malformed__': '1'};
  }
}

/// مضيفا الرجوع المسموحان: استرجاع كلمة السر، ورجوع الدخول بجوجل/تأكيد البريد (كلاهما PKCE بكود فقط).
/// كان login-callback مرفوضًا هنا فيعود المستخدم للتطبيق بلا جلسة.
bool _isOurCallbackHost(Uri uri) => uri.scheme == 'app.mizan.mizan' && (uri.host == 'reset-callback' || uri.host == 'login-callback');

bool isSafeAuthCallbackUri(Uri uri) {
  if (!_isOurCallbackHost(uri)) return false;
  final qAll = uri.queryParametersAll;
  final frag = _safeFragmentParams(uri);
  const banned = ['access_token', 'refresh_token', '__malformed__'];
  for (final b in banned) {
    if (qAll.containsKey(b) || frag.containsKey(b)) return false;
  }
  final qCodes = qAll['code'] ?? const <String>[];
  final fCode = frag['code'];
  final codes = [...qCodes, if (fCode != null) fCode];
  return codes.length == 1 && codes.single.isNotEmpty;
}

/// تصنيف رابط عميق وارد يخص مخطط التطبيق. نميّز بين أربع حالات:
/// notOurs (ليس رابط استرجاع أصلًا)، safeCode (PKCE صالح)، errorLink (رابط
/// استرجاع من الخادم لكنه يحمل خطأ: منتهي/مستعمل — يستحق رسالة للمستخدم)،
/// unsafe (توكنات خام أو مدخلات غامضة: رفض أمني صامت بلا دعوة لإعادة المحاولة).
enum AuthCallbackKind { notOurs, safeCode, errorLink, unsafe }

AuthCallbackKind classifyAuthCallbackUri(Uri uri) {
  if (!_isOurCallbackHost(uri)) return AuthCallbackKind.notOurs;
  final qAll = uri.queryParametersAll;
  final frag = _safeFragmentParams(uri);
  const banned = ['access_token', 'refresh_token', '__malformed__'];
  for (final b in banned) {
    if (qAll.containsKey(b) || frag.containsKey(b)) return AuthCallbackKind.unsafe;
  }
  final qCodes = qAll['code'] ?? const <String>[];
  final fCode = frag['code'];
  final codes = [...qCodes, if (fCode != null) fCode];
  if (codes.length == 1 && codes.single.isNotEmpty) return AuthCallbackKind.safeCode;
  // رابط خطأ من الخادم (مثل error_code=otp_expired) أو شكل رابط استرجاع بلا كود:
  // جاء من مسار الاسترجاع غالبًا، فالمستخدم يستحق تفسيرًا بدل التجاهل الصامت.
  if (qAll.containsKey('error') || qAll.containsKey('error_code') || frag.containsKey('error') || frag.containsKey('error_code')) {
    return AuthCallbackKind.errorLink;
  }
  return codes.isEmpty ? AuthCallbackKind.errorLink : AuthCallbackKind.unsafe;
}

/// أحداث روابط الاسترجاع الفاشلة (منتهية/مستعملة) ليعرضها التطبيق للمستخدم.
/// حدث وصل قبل أن يبدأ مستمع الواجهة (تشغيل بارد عبر الرابط) يُحفظ ويُسلَّم لأول مستمع.
bool _pendingRecoveryLinkError = false;
final StreamController<void> _recoveryLinkErrorSink = StreamController<void>.broadcast();
Stream<void> get recoveryLinkErrorEvents => Stream.multi((c) {
      if (_pendingRecoveryLinkError) {
        _pendingRecoveryLinkError = false;
        c.add(null);
      }
      final sub = _recoveryLinkErrorSink.stream.listen(c.add);
      c.onCancel = sub.cancel;
    });

/// النسخة المسلّكة من فحص الرابط: نفس قرار القبول الأمني، وتُبلّغ عن روابط الخطأ.
/// تُمرَّر إلى detectSessionInUriPredicate فترى كل رابط وارد، فلا نحتاج مستمع روابط إضافيًّا.
bool guardedAuthCallbackPredicate(Uri uri) {
  final kind = classifyAuthCallbackUri(uri);
  if (kind == AuthCallbackKind.errorLink && !_recoveryLinkErrorSink.isClosed) {
    // يُحفظ الحدث فقط إن لم يوجد مستمع حي يسلَّم إليه الآن (تشغيل بارد عبر الرابط).
    if (!_recoveryLinkErrorSink.hasListener) _pendingRecoveryLinkError = true;
    _recoveryLinkErrorSink.add(null);
  }
  return kind == AuthCallbackKind.safeCode;
}
