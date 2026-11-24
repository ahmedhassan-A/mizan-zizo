import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'auth_state.dart';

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
}

/// مخزن توكنات الأجهزة على الخادم (جدول device_tokens، الهجرة 0010): صفوف المستخدم نفسه فقط.
abstract class PushTokenStore {
  Future<void> save(String token);
  Future<void> remove(String token);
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
}

class SupabasePushTokenStore implements PushTokenStore {
  SupabasePushTokenStore(this._c);
  final SupabaseClient _c;
  @override
  Future<void> save(String token) async {
    await _c.rpc('register_device_token', params: {'p_token': token, 'p_platform': 'android'});
  }

  @override
  Future<void> remove(String token) async {
    await _c.rpc('unregister_device_token', params: {'p_token': token});
  }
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
      await store.save(t);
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

/// يعيد محاولة حذف توكن تُرك من خروج فشل فيه الحذف. حذف التوكن لا يحتاج جلسة (من يحمل النص يحذف صفه).
Future<void> retryPendingPushCleanup(PushTokenStore store) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final t = prefs.getString(_kPendingCleanup);
    if (t == null || t.isEmpty) return;
    await store.remove(t);
    await prefs.remove(_kPendingCleanup);
  } catch (_) {}
}

/// عند الخروج: نسجّل التوكن كـ"قيد التنظيف"، نحذف صفه من الخادم، نبطله عند FCM، ثم نمسح العلامة.
/// لو فشل الحذف تبقى العلامة وتُعاد المحاولة عند بدء التطبيق التالي وقبل أي تسجيل جديد (بلا جلسة).
/// الإبطال عند FCM يقطع التوصيل حتى لو فشل الخادم. أفضل جهد: الفشل لا يمنع الخروج.
final pushUnregisterProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final g = ref.read(pushGatewayProvider);
    final store = ref.read(pushTokenStoreProvider);
    if (g == null) return;
    String? t;
    try {
      t = await g.token();
    } catch (_) {}
    if (t != null && t.isNotEmpty && store != null) {
      try {
        (await SharedPreferences.getInstance()).setString(_kPendingCleanup, t);
      } catch (_) {}
      await retryPendingPushCleanup(store);
    }
    try {
      await g.revokeToken();
    } catch (_) {}
    ref.read(pushControllerProvider.notifier).reset();
  };
});
