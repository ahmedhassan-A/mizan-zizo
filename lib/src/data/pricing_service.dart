import 'package:decimal/decimal.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';

import '../pricing/derive.dart';
import '../pricing/models.dart';
import '../pricing/provider.dart';
import 'auth_state.dart';
import 'local_price_history.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// مزود البقعة: الافتراضي حتمي تجريبي موسوم «بيانات تجريبية» للاختبارات والتطوير
/// (10.1)؛ التطبيق الحقيقي يستبدله في main.dart بـ LiveWithCacheProvider
/// (gold-api.com للمعادن + Frankfurter v2 للعملات — مجانيان بلا مفتاح، موسومان
/// «عالمي مشتق» بصدق). ممنوع عرض «سوق عالمي» كاذب أو «محلي» غير مرخص (R4).
final spotProviderProvider = Provider<SpotProvider>((ref) => MockProvider());

final pricingConfigProvider = Provider<PricingConfig>(
  (ref) => PricingConfig.defaults,
);

/// لوحة الأسعار الحية (أو التجريبية الموسومة).
final priceBoardProvider = FutureProvider<PriceBoard>((ref) async {
  final provider = ref.watch(spotProviderProvider);
  final config = ref.watch(pricingConfigProvider);
  final spot = await provider.fetch();
  // إغلاق أمس من السجل المحلي؛ بلا إغلاق (أول يوم، أو لا لقطة أمس) تُعرض نسب التغير «—» (9.8).
  Map<String, Decimal> prev = const <String, Decimal>{};
  try {
    prev = ref.read(priceHistoryRecorderProvider)?.previousCloseMap() ?? prev;
  } catch (_) {
    // فشل قراءة السجل = «—» صادقة لا نسبة مخترعة.
  }
  final board = PriceDeriver(config).derive(spot, prevCloseEgp: prev);
  try {
    ref.read(priceHistoryRecorderProvider)?.record(board);
  } catch (_) {
    // فشل التسجيل لا يعطّل عرض الأسعار؛ السجل يفوّت اللقطة فقط (ويبقى «مفيش بيانات» صادقًا).
  }
  return board;
});

/// ساعة القِدم المحلية: وقت الجهاز الحالي، تتحدث بدقيقة محلية وعند العودة من الخلفية.
/// لا علاقة لها بالشبكة: لا تجلب أسعارًا، وحدود المزود والتراجع كما هي.
class FreshnessClock extends Notifier<DateTime> {
  Timer? _timer;

  @override
  DateTime build() {
    ref.onDispose(() => _timer?.cancel());
    return mizanNow();
  }

  void touch() => state = mizanNow();

  void startTicker() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => touch());
  }
}

final freshnessClockProvider = NotifierProvider<FreshnessClock, DateTime>(
  FreshnessClock.new,
);

/// مدة فتح «قارن» بالمكافأة الإعلانية المعتمدة: 12 ساعة بالضبط (19.10أ، اعتماد
/// المالك 22 نوفمبر 01:13). المنح محلي (انظر CompareUnlockEndsAt)؛ لا سلطة خادمية.
const kCompareUnlockWindow = Duration(hours: 12);

/// لحظة انتهاء فتح «قارن» الحالية للنطاق الحالي (ضيف، أو user:ID).
/// هذا منح محلي على الجهاز، مش استحقاقًا خادميًّا: لا يوجد جدول RewardUnlock ولا تحقق
/// من الخادم. يُحفظ في SharedPreferences مع نطاق صاحبه، فيرجع بعد إعادة التشغيل لنفس
/// النطاق فقط (ضيف لا يمنح مستخدمًا، ومستخدم لا يمنح آخر). عند تغيّر الحساب يُصفَّر ثم
/// يُحمَّل منح النطاق الجديد إن وُجد.
/// حدود معروفة: (1) المستخدم يقدر يعدّل ساعة الجهاز أو يمسح بيانات التطبيق؛ عند التحميل
/// نقصّ الباقي على 12 ساعة من «الآن» فقط، فتقديم الساعة لا يمدّ النافذة بعد إعادة التشغيل،
/// لكن تأخيرها قبل التحميل يعيد فتحًا لمدة 12 ساعة. (2) المنح لا يتزامن بين الأجهزة.
/// (3) لا مسار إنتاجي يكتبه إلا RewardedCompareRequester بعد ردّ «اكتسب» حقيقي.
class CompareUnlockEndsAt extends Notifier<DateTime?> {
  static const prefsKey = 'compare_unlock_v1';
  String _scope = 'guest';

  /// النطاق الذي يُمنح له الآن، يُقرأ من حالة الحساب مباشرة (لا من نسخة مخزنة)،
  /// فلا يتأخر عن تغيّر الحساب حتى لو لم يكن أحد يراقب هذا المزوّد.
  String get scope {
    final uid = ref.read(authProvider).userId;
    return uid == null ? 'guest' : 'user:$uid';
  }

  @override
  DateTime? build() {
    final uid = ref.watch(authProvider.select((a) => a.userId));
    _scope = uid == null ? 'guest' : 'user:$uid';
    _load(_scope);
    return null;
  }

  Future<void> _load(String scope) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null) return;
      final i = raw.lastIndexOf('|');
      if (i <= 0) return;
      if (raw.substring(0, i) != scope) return;
      final ms = int.tryParse(raw.substring(i + 1));
      if (ms == null) return;
      final now = mizanNow();
      var ends = DateTime.fromMillisecondsSinceEpoch(ms);
      final cap = now.add(kCompareUnlockWindow);
      if (ends.isAfter(cap)) ends = cap;
      if (!ends.isAfter(now)) return;
      if (_scope != scope || state != null) return;
      state = ends;
    } catch (_) {
      // فشل القراءة = مقفل (الأمان قبل الراحة).
    }
  }

  /// لا يستدعيها إلا مسار الاستحقاق الحقيقي (والاختبارات).
  void grantUntil(DateTime endsAt) {
    state = endsAt;
    _persist(scope, endsAt);
  }

  Future<void> _persist(String scope, DateTime endsAt) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKey,
        '$scope|${endsAt.millisecondsSinceEpoch}',
      );
    } catch (_) {
      // المنح يبقى في الذاكرة؛ فشل الحفظ يعني فقط فقدانه عند إعادة التشغيل.
    }
  }
}

final compareUnlockEndsAtProvider =
    NotifierProvider<CompareUnlockEndsAt, DateTime?>(CompareUnlockEndsAt.new);

/// فتح «قارن» محسوب من لحظة الانتهاء فوق ساعة الحداثة: تنتهي المهلة آليًّا في
/// لحظتها (الوصول للحظة الانتهاء = قفل)، وتنعكس على الشاشة بلا إعادة تشغيل.
final compareUnlockProvider = Provider<bool>((ref) {
  final endsAt = ref.watch(compareUnlockEndsAtProvider);
  if (endsAt == null) return false;
  return ref.watch(freshnessClockProvider).isBefore(endsAt);
});

/// تفعيل المؤقت المحلي الدوري (يُفعَّل في التطبيق الحقيقي فقط؛ الاختبارات تستدعي touch()).
final freshnessTickerEnabledProvider = Provider<bool>((ref) => false);

/// لوحة الأسعار كما تُعرض: مستوى القِدم يتبع عمر capturedAt الحالي، فلا «حديث» فوق بيانات قديمة.
final freshBoardProvider = Provider<AsyncValue<PriceBoard>>((ref) {
  final now = ref.watch(freshnessClockProvider);
  final raw = ref.watch(priceBoardProvider);
  // الوقت الأحدث: لا نرجع للوراء لو الساعة المخزنة أقدم من لحظة اشتقاق اللوحة.
  final effective = mizanNow().isAfter(now) ? mizanNow() : now;
  return raw.whenData((b) => b.withAgeAt(effective));
});
