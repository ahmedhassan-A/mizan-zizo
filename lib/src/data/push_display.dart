import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/assets/catalog.dart';

/// عرض إشعار التنبيه (رسائل بيانات فقط) والمعالج الخلفي. المنطق القرارى نقي ومُختبَر؛ التنفيذ الأصلي (قناة/عرض/نقر)
/// غير مُجرَّب على جهاز ولا ببناء، ويُؤجَّل لمرحلة APK/الجهاز.
const _kUidMarker = 'push.uid';
const kAlertChannelId = 'mizan_price_alerts';

/// علامة «الحساب الداخل الآن» لعزل المستلم في عملية الخلفية (لا جلسة Riverpod هناك).
/// تُكتب عند الدخول وتُمسح أول خطوة في الخروج؛ فشلها = الإسقاط وليس العرض.
Future<void> setPushUidMarker(String? uid, {FlutterSecureStorage store = const FlutterSecureStorage()}) async {
  if (uid == null) {
    await store.delete(key: _kUidMarker);
  } else {
    await store.write(key: _kUidMarker, value: uid);
  }
}

Future<String?> readPushUidMarker({FlutterSecureStorage store = const FlutterSecureStorage()}) => store.read(key: _kUidMarker);

class AlertNotice {
  const AlertNotice({required this.title, required this.body, required this.payload, required this.id});
  final String title;
  final String body;
  final String payload;
  final int id;
}

/// يقرر ماذا يُعرض. null = لا شيء (الإسقاط هو الافتراضي).
/// يعرض فقط: kind=='alert' + uid يطابق الحساب الداخل + أصل معروف + معرّف قاعدة صالح.
/// النص لا يذكر سعرًا (الخادم لا يرسل رقمًا)، فلا رقم مضلل؛ التطبيق يعرض السعر الحي عند الفتح.
AlertNotice? decideAlertNotice(Map<String, String> data, String? signedInUid) {
  if (signedInUid == null || data['uid'] != signedInUid) return null;
  if (data['kind'] != 'alert') return null;
  final asset = kAssetByCode[data['asset'] ?? ''];
  final rule = data['rule'] ?? '';
  if (asset == null || rule.isEmpty || rule.length > 64) return null;
  return AlertNotice(
    title: 'تنبيه سعر: ${asset.nameAr}',
    body: 'السعر وصل للحد اللي حددته. افتح ميزان لتشوف السعر الحالي.',
    payload: 'alert:${asset.code}',
    id: rule.hashCode & 0x7fffffff,
  );
}

abstract class NoticeSink {
  Future<void> show(AlertNotice n);

  /// إلغاء إشعار معروض/معلّق (افتراضي: لا شيء للتنفيذات الوهمية).
  Future<void> cancel(int id) async {}

  /// إلغاء كل إشعارات هذا التطبيق المعروضة (عند الخروج/الحذف/انتهاء الجلسة).
  Future<void> cancelAll() async {}
}

class LocalNoticeSink implements NoticeSink {
  static final _plugin = FlutterLocalNotificationsPlugin();

  static Future<void> init({DidReceiveNotificationResponseCallback? onTap}) async {
    await _plugin.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
      onDidReceiveNotificationResponse: onTap,
    );
  }

  /// نقر بارد: الإشعار الذي فتح التطبيق (إن وجد). null غير ذلك.
  static Future<String?> launchPayload() async {
    final d = await _plugin.getNotificationAppLaunchDetails();
    return d?.didNotificationLaunchApp == true ? d?.notificationResponse?.payload : null;
  }

  @override
  Future<void> cancel(int id) async {
    await init();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  @override
  Future<void> show(AlertNotice n) async {
    await init();
    await _plugin.show(
      id: n.id,
      title: n.title,
      body: n.body,
      payload: n.payload,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          kAlertChannelId,
          'تنبيهات الأسعار',
          channelDescription: 'إشعار عند وصول سعر لحدّك',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}

/// نقطة دخول رسائل الخلفية/المنتهي: تحقق المستلم ثم العرض. لا شبكة ولا جلسة. أي فشل = لا شيء.
Future<void> handleBackgroundData(Map<String, String> data, {NoticeSink? sink, Future<String?> Function()? readUid}) async {
  try {
    final read = readUid ?? readPushUidMarker;
    final uid = await read();
    final n = decideAlertNotice(data, uid);
    if (n == null) return;
    final s = sink ?? LocalNoticeSink();
    await s.show(n);
    // سباق الخروج: لو اختفت/تغيّرت العلامة أثناء العرض نسحب الإشعار فورًا (أفضل جهد؛ نافذة صغيرة تبقى).
    final after = await read();
    if (after != uid) await s.cancel(n.id);
  } catch (e) {
    if (kDebugMode) debugPrint('push bg: $e');
  }
}

/// حمولة النقر → وجهة (أصل). يتجاهل أي شيء غير مطابق.
String? tapTargetAsset(String? payload) {
  if (payload == null || !payload.startsWith('alert:')) return null;
  final code = payload.substring(6);
  return kAssetByCode.containsKey(code) ? code : null;
}

/// يسحب كل إشعارات التنبيه المعروضة من الحساب السابق. أفضل جهد، لا يرمي.
Future<void> clearDisplayedNotices({NoticeSink? sink}) async {
  try {
    await (sink ?? LocalNoticeSink()).cancelAll();
  } catch (_) {}
}
