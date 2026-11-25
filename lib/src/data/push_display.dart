import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/assets/catalog.dart';

/// عرض إشعار التنبيه (رسائل بيانات فقط) والمعالج الخلفي. المنطق القرارى نقي ومُختبَر؛ التنفيذ الأصلي (قناة/عرض/نقر)
/// غير مُجرَّب على جهاز ولا ببناء، ويُؤجَّل لمرحلة APK/الجهاز.
const _kUidMarker = 'push.uid';
const kAlertChannelId = 'mizan_price_alerts';

/// علامة «الحساب الداخل الآن» لعزل المستلم في عملية الخلفية (لا جلسة Riverpod هناك).
/// تُكتب عند الدخول وتُمسح أول خطوة في الخروج؛ فشلها = الإسقاط وليس العرض.
///
/// التحديثات متسلسلة في طابور واحد (الأخيرة تكتب أخيرًا، فلا تتجاوز كتابة قديمة مسحًا أو كتابة أحدث).
/// الانتقال من حساب لآخر بلا خروج (رابط استرجاع فاشل/نسيت كلمة السر) يكتب الجديد؛ لو فشلت الكتابة
/// يُحاوَل مسح العلامة فتبقى فارغة (إسقاط) بدل بقاء حساب سابق. لا نافذة مسح قبل الكتابة، وكتابة نفس
/// الحساب مرة ثانية في هذه العملية تُتخطّى. يبقى فقط فشل الكتابة والمسح معًا في التخزين الآمن نفسه
/// (عطل جهاز؛ لا يُدّعى سدّه من المصدر)، ونافذة ميلي ثوانٍ بين تغيّر الحساب وانتهاء الكتابة.
Future<void> _markerChain = Future<void>.value();
FlutterSecureStorage? _lastStore;
String? _lastWrittenUid; // آخر قيمة نجحت كتابتها في هذه العملية على _lastStore (null = غير معروف/ممسوح)

Future<void> setPushUidMarker(String? uid, {FlutterSecureStorage store = const FlutterSecureStorage()}) {
  final run = _markerChain.catchError((_) {}).then((_) => _applyMarker(uid, store));
  _markerChain = run.catchError((_) {});
  return run;
}

Future<void> _applyMarker(String? uid, FlutterSecureStorage store) async {
  if (!identical(_lastStore, store)) {
    _lastStore = store;
    _lastWrittenUid = null;
  }
  if (uid == null) {
    _lastWrittenUid = null; // أي نتيجة بعد هذا غير معروفة حتى تنجح كتابة جديدة
    await store.delete(key: _kUidMarker);
    return;
  }
  if (_lastWrittenUid == uid) return;
  _lastWrittenUid = null;
  try {
    await store.write(key: _kUidMarker, value: uid);
    _lastWrittenUid = uid;
    return;
  } catch (_) {
    await store.delete(key: _kUidMarker); // فشل الكتابة: لا نترك حسابًا سابقًا؛ فشل المسح يصل للمستدعي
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
AlertNotice? decideAlertNotice(Map<String, String> data, String? signedInUid, {bool english = false}) {
  if (signedInUid == null || data['uid'] != signedInUid) return null;
  if (data['kind'] != 'alert') return null;
  final asset = kAssetByCode[data['asset'] ?? ''];
  final rule = data['rule'] ?? '';
  if (asset == null || rule.isEmpty || rule.length > 64) return null;
  return AlertNotice(
    title: english ? 'Price alert: ${kAssetNamesEn[asset.code] ?? asset.label}' : 'تنبيه سعر: ${asset.nameAr}',  // l10n-ok: Arabic half of the push title branch (English twin on the same line)
    body: english
        ? 'The price reached the limit you set. Open Mizan to see the current price.'
        : 'السعر وصل للحد اللي حددته. افتح ميزان لتشوف السعر الحالي.',  // l10n-ok: Arabic half of the push body branch (English twin on the same line)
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
    final en = await readPushEnglish();
    await _plugin.show(
      id: n.id,
      title: n.title,
      body: n.body,
      payload: n.payload,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          kAlertChannelId,
          en ? 'Price alerts' : 'تنبيهات الأسعار',  // l10n-ok: Arabic half of the channel-name branch (English twin on the same line)
          channelDescription: en ? 'Notifies you when a price reaches your target' : 'إشعار عند وصول سعر لحدّك',  // l10n-ok: Arabic half of the channel-description branch (English twin on the same line)
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
}

/// لغة الإشعار من الإعداد المحفوظ (settings.language) لا من متغير عام: عملية الخلفية لا تشغّل MizanApp.
/// أي فشل في القراءة = العربية (الافتراضي).
Future<bool> readPushEnglish() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return switch (prefs.getString('settings.language')) {
      'en' => true,
      'system' => ui.PlatformDispatcher.instance.locale.languageCode == 'en',
      _ => false,
    };
  } catch (_) {
    return false;
  }
}

/// نقطة دخول رسائل الخلفية/المنتهي: تحقق المستلم ثم العرض. لا شبكة ولا جلسة. أي فشل = لا شيء.
Future<void> handleBackgroundData(Map<String, String> data,
    {NoticeSink? sink, Future<String?> Function()? readUid, Future<bool> Function()? readEnglish}) async {
  try {
    final read = readUid ?? readPushUidMarker;
    final uid = await read();
    final n = decideAlertNotice(data, uid, english: await (readEnglish ?? readPushEnglish)());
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
