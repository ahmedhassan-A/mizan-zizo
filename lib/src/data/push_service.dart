import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'auth_state.dart';
import 'push_display.dart';

/// حالة إذن الإشعارات في النظام. unavailable = الإعداد الأصلي (Firebase) غير موجود أو فشل.
enum PushPermission { granted, denied, notDetermined, unavailable }

/// بوابة ضيقة فوق FCM: الاختبارات تزوّفها، ولا يُستدعى أي شيء أصلي بدونها.
abstract class PushGateway {
  Future<PushPermission> permission();

  /// يطلب إذن النظام. لا يُنادى إلا بعد شرح داخل التطبيق وضغط المستخدم.
  Future<PushPermission> request();
  Future<String?> token();

  /// يبطل التوكن الحالي عند FCM (يتولّد غيره لاحقًا). يُنادى عند الخروج.
  Future<void> revokeToken();

  /// رسائل البيانات (data-only) الواصلة والتطبيق في المقدمة. لا شيء يُعرض منها تلقائيًا.
  Stream<Map<String, String>> get messages;
}

/// مخزن توكنات الأجهزة على الخادم (جدول device_tokens، الهجرة 0010): صفوف المستخدم نفسه فقط.
abstract class PushTokenStore {
  /// يسجّل التوكن باسم المستخدم الحالي مع سر الجهاز. يفشل لو التوكن لحساب أو جهاز آخر. ويحرّر صفوف هذا الجهاز لحسابات أخرى.
  Future<void> register(String token, String secret);

  /// يحذف كل صفوف هذا الجهاز بسرّه (بلا جلسة). نص التوكن وحده لا يكفي لحذف شيء.
  Future<void> release(String secret);

  /// نبض: المالك الداخل يجدد last_seen_at. المرسل يتجاهل الصفوف الأقدم من حد الطزاجة.
  Future<void> touch(String token, String secret);

  /// يردّ النونس الذي أرسله الخادم إلى هذا التوكن. true فقط لو طابق (مالك + سر جهاز + نونس غير منتهٍ).
  Future<bool> confirm(String token, String secret, String nonce);
}

const _kDeviceSecret = 'push.deviceSecret';

/// سر عشوائي لكل تثبيت (32 بايت) في التخزين الآمن (Keystore عبر flutter_secure_storage)، لا SharedPreferences.
/// يُرسَل للخادم مرة مع التسجيل؛ الخادم يحفظ بصمته فقط. لو تعذّرت القراءة/الكتابة نرمي: لا تسجيل بلا سر آمن.
/// حدود: الجهاز المكسور (root) يقرأه؛ نسخة احتياطية مستعادة على جهاز آخر لا تفكّ مفتاح Keystore (غير مُجرَّب على جهاز).
Future<String> deviceSecret() async {
  const store = FlutterSecureStorage();
  var v = await store.read(key: _kDeviceSecret);
  if (v == null || v.length < 32) {
    final r = Random.secure();
    v = base64Url.encode(List<int>.generate(32, (_) => r.nextInt(256)));
    await store.write(key: _kDeviceSecret, value: v);
  }
  return v;
}

class FirebasePushGateway implements PushGateway {
  Future<FirebaseMessaging?> _fm() async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      return FirebaseMessaging.instance;
    } catch (_) {
      return null;
    }
  }

  PushPermission _map(AuthorizationStatus s) => switch (s) {
        AuthorizationStatus.authorized || AuthorizationStatus.provisional => PushPermission.granted,
        AuthorizationStatus.denied || AuthorizationStatus.deniedPermanently => PushPermission.denied,
        AuthorizationStatus.notDetermined => PushPermission.notDetermined,
      };

  @override
  Future<PushPermission> permission() async {
    final fm = await _fm();
    if (fm == null) return PushPermission.unavailable;
    return _map((await fm.getNotificationSettings()).authorizationStatus);
  }

  @override
  Future<PushPermission> request() async {
    final fm = await _fm();
    if (fm == null) return PushPermission.unavailable;
    return _map((await fm.requestPermission()).authorizationStatus);
  }

  @override
  Future<String?> token() async => (await _fm())?.getToken();

  @override
  Future<void> revokeToken() async => (await _fm())?.deleteToken();

  @override
  Stream<Map<String, String>> get messages => FirebaseMessaging.onMessage
      .map((m) => m.data.map((k, v) => MapEntry(k, v.toString())));
}

/// يطلب من الخادم إرسال نونس التأكيد لهذا التوكن (الخادم يتحقق أنه صف المستخدم نفسه وغير مؤكد). بدون هذا الطلب لا يُؤكَّد أي جهاز
/// فلا يصله إشعار خادم. أفضل جهد: الفشل لا يمنع التسجيل، ويُعاد الطلب في النبض التالي.
abstract interface class PushChallenger {
  Future<void> requestChallenge(String token);
}

Future<void> _challengeIfSupported(PushTokenStore store, String token) async {
  if (store is! PushChallenger) return;
  try {
    await (store as PushChallenger).requestChallenge(token);
  } catch (_) {}
}

class SupabasePushTokenStore implements PushTokenStore, PushChallenger {
  SupabasePushTokenStore(this._c);
  final SupabaseClient _c;

  @override
  Future<void> requestChallenge(String token) async {
    await _c.functions.invoke('push-alerts', body: {'mode': 'challenge', 'token': token});
  }

  @override
  Future<void> register(String token, String secret) async {
    await _c.rpc('register_device_token', params: {'p_token': token, 'p_secret': secret, 'p_platform': 'android'});
  }

  @override
  Future<void> release(String secret) async {
    await _c.rpc('release_device', params: {'p_secret': secret});
  }

  @override
  Future<void> touch(String token, String secret) async {
    await _c.rpc('touch_device_token', params: {'p_token': token, 'p_secret': secret});
  }

  @override
  Future<bool> confirm(String token, String secret, String nonce) async =>
      (await _c.rpc('confirm_device_token', params: {'p_token': token, 'p_secret': secret, 'p_nonce': nonce})) == true;
}

final pushGatewayProvider = Provider<PushGateway?>((ref) => null);
final pushTokenStoreProvider = Provider<PushTokenStore?>((ref) => null);

/// true فقط حين يكون مرسل إشعارات حقيقي شغّالًا على الخادم. لا يوجد الآن، فالواجهة لا تدّعي توصيلًا.
final pushSenderLiveProvider = Provider<bool>((ref) => false);

enum PushPhase { idle, working, registered, denied, unavailable, failed }

class PushState {
  const PushState({this.phase = PushPhase.idle});
  final PushPhase phase;
}

class PushController extends Notifier<PushState> {
  @override
  PushState build() => const PushState();

  void reset() => state = const PushState();

  /// يُنادى بعد شرح داخل التطبيق وضغط صريح. كل أو لا شيء: التوكن لا يُعتبر مسجّلًا إلا بعد حفظه على الخادم.
  Future<void> enable() async {
    final g = ref.read(pushGatewayProvider);
    final store = ref.read(pushTokenStoreProvider);
    if (g == null || store == null) {
      state = const PushState(phase: PushPhase.unavailable);
      return;
    }
    if (ref.read(authProvider).isGuest) {
      state = const PushState(phase: PushPhase.failed);
      return;
    }
    state = const PushState(phase: PushPhase.working);
    await retryPendingPushCleanup(store);
    try {
      final p = await g.request();
      if (p == PushPermission.unavailable) {
        state = const PushState(phase: PushPhase.unavailable);
        return;
      }
      if (p != PushPermission.granted) {
        state = const PushState(phase: PushPhase.denied);
        return;
      }
      // توكن جديد دائمًا: لا نعيد استخدام توكن قد يكون مرتبطًا بحساب سابق على نفس الجهاز.
      try {
        await g.revokeToken();
      } catch (_) {}
      final t = await g.token();
      if (t == null || t.isEmpty) {
        state = const PushState(phase: PushPhase.failed);
        return;
      }
      final secret = await deviceSecret();
      try {
        await store.register(t, secret);
      } catch (_) {
        // حجز/تعارض (توكن مسجّل لغيرنا): نبدّل التوكن مرة واحدة ونعيد. المهاجم لا يستطيع تخمين توكن جديد.
        await g.revokeToken();
        final t2 = await g.token();
        if (t2 == null || t2.isEmpty || t2 == t) rethrow;
        await store.register(t2, secret);
        await _challengeIfSupported(store, t2);
        state = const PushState(phase: PushPhase.registered);
        return;
      }
      await _challengeIfSupported(store, t);
      state = const PushState(phase: PushPhase.registered);
    } catch (_) {
      state = const PushState(phase: PushPhase.failed);
    }
  }
}

final pushControllerProvider = NotifierProvider<PushController, PushState>(PushController.new);

/// عند الخروج: نحذف صف التوكن من الخادم (وما زال المستخدم داخلًا) ثم نبطل التوكن عند FCM،
/// فلا تصل إشعارات الحساب السابق لمن يدخل بعده على نفس الجهاز. أفضل جهد: الفشل لا يمنع الخروج.
const _kPendingCleanup = 'push.pendingCleanup';

/// يعيد محاولة تحرير صفوف هذا الجهاز من خروج فشل فيه التحرير. لا يحتاج جلسة: يكفي سر الجهاز.
Future<void> retryPendingPushCleanup(PushTokenStore store) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_kPendingCleanup) != true) return;
    await store.release(await deviceSecret());
    await prefs.remove(_kPendingCleanup);
  } catch (_) {}
}

/// نبض عند فتح التطبيق وهو داخل: تسجيل متكرر آمن (يجدد last_seen_at ويعيد إنشاء صف حذفه التنظيف)، فقط إن كان الإذن ممنوحًا. أفضل جهد.
Future<void> pushHeartbeat(PushGateway g, PushTokenStore store) async {
  try {
    if (await g.permission() != PushPermission.granted) return;
    final t = await g.token();
    if (t == null || t.isEmpty) return;
    await store.register(t, await deviceSecret());
    await _challengeIfSupported(store, t);
  } catch (_) {}
}

/// عند الخروج: علامة "قيد التنظيف"، تحرير صفوف الجهاز على الخادم بسرّه، إبطال التوكن عند FCM، ثم مسح العلامة.
/// لو فشل التحرير تبقى العلامة وتُعاد المحاولة عند بدء التطبيق وقبل أي تسجيل جديد. التسجيل الجديد نفسه
/// يحرّر على الخادم صفوف هذا الجهاز لحسابات أخرى. نص التوكن وحده لا يحذف ولا ينقل شيئًا.
/// أفضل جهد: الفشل لا يمنع الخروج.
final pushUnregisterProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    // أول خطوة: علامة الحساب تُمسح فورًا، فلا تعرض عملية الخلفية شيئًا لهذا الحساب بعد الآن حتى لو فشل الباقي.
    try {
      await setPushUidMarker(null);
    } catch (_) {}
    await clearDisplayedNotices();
    final g = ref.read(pushGatewayProvider);
    final store = ref.read(pushTokenStoreProvider);
    if (g == null) return;
    if (store != null) {
      try {
        (await SharedPreferences.getInstance()).setBool(_kPendingCleanup, true);
      } catch (_) {}
      await retryPendingPushCleanup(store);
    }
    try {
      await g.revokeToken();
    } catch (_) {}
    ref.read(pushControllerProvider.notifier).reset();
  };
});

/// قرار جهاز واحد لرسالة بيانات: تحقق المستلم على الجهاز نفسه. الرسالة تحمل uid المالك المقصود؛
/// لو لا يطابق الحساب الداخل الآن (أو لا حساب) تُسقَط ولا يُعرض شيء ولا يُردّ شيء.
enum PushAction { confirm, drop }

PushAction routePushMessage(Map<String, String> data, String? signedInUid) {
  final uid = data['uid'];
  if (signedInUid == null || uid == null || uid != signedInUid) return PushAction.drop;
  if (data['kind'] == 'confirm' && (data['nonce'] ?? '').isNotEmpty) return PushAction.confirm;
  return PushAction.drop;
}

/// يستمع لرسائل البيانات ويطبّق تحقق المستلم. يُنادى مرة بعد التسجيل/عند البدء وهو داخل.
/// الخلفية/المنتهي: mizanBackgroundHandler يعرض التنبيهات فقط (بعد تحقق المستلم)؛ تأكيد الاستلام (confirm) يتم والتطبيق مفتوحًا فقط. كله غير مُجرَّب على جهاز.
final pushListenerProvider = Provider<Future<StreamSubscription<Map<String, String>>?> Function()>((ref) {
  return () async {
    final g = ref.read(pushGatewayProvider);
    final store = ref.read(pushTokenStoreProvider);
    if (g == null || store == null) return null;
    return g.messages.listen((m) async {
      try {
        final uid = ref.read(authProvider).userId;
        if (m['kind'] == 'alert') {
          // المقدمة: لا يعرض نظام التشغيل شيئًا لرسائل البيانات، فنعرض نحن بعد نفس تحقق المستلم.
          await handleBackgroundData(m, readUid: () async => uid);
          return;
        }
        if (routePushMessage(m, uid) != PushAction.confirm) return;
        final t = await g.token();
        if (t == null || t.isEmpty) return;
        await store.confirm(t, await deviceSecret(), m['nonce']!);
      } catch (_) {}
    });
  };
});

/// معالج الخلفية/المنتهي (عملية منفصلة بلا Riverpod). يمرّر البيانات فقط؛ القرار في handleBackgroundData.
@pragma('vm:entry-point')
Future<void> mizanBackgroundHandler(RemoteMessage message) async {
  await handleBackgroundData({for (final e in message.data.entries) e.key: '${e.value}'});
}

/// يسجّل المعالج الخلفي. أفضل جهد؛ الفشل لا يمنع التشغيل.
Future<void> registerPushBackground() async {
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(mizanBackgroundHandler);
  } catch (_) {}
}
