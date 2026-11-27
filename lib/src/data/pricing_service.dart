import 'package:decimal/decimal.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/clock.dart';

import '../pricing/derive.dart';
import '../pricing/models.dart';
import '../pricing/pricing_remote_config.dart';
import '../pricing/provider.dart';
import 'auth_state.dart';
import 'local_price_history.dart';

import 'package:shared_preferences/shared_preferences.dart';

/// مزود البقعة: الافتراضي حتمي تجريبي موسوم «بيانات تجريبية» للاختبارات والتطوير
/// (10.1)؛ التطبيق الحقيقي يستبدله في main.dart بـ LiveWithCacheProvider
/// (gold-api.com للمعادن + Frankfurter v2 للعملات — مجانيان بلا مفتاح، موسومان
/// «عالمي مشتق» بصدق). ممنوع عرض «سوق عالمي» كاذب أو «محلي» غير مرخص (R4).
final spotProviderProvider = Provider<SpotProvider>((ref) => MockProvider());

/// مصدر الإعدادات عن بُعد: null (الافتراضي) = القيم الافتراضية المدمجة فقط.
/// القيمة الابتدائية/الاحتياطية للتسعير. الافتراضي محايد (للاختبارات ومطابقة الخادم)؛
/// التطبيق الحقيقي يضبطها على تقدير سعر التاجر من main.dart.
final pricingBaseConfigProvider = Provider<PricingConfig>((ref) => PricingConfig.defaults);

final pricingConfigSourceProvider = Provider<PricingConfigSource?>((ref) => null);

const _pricingConfigPrefsKey = 'pricing_config_v1';

/// إعداد التسعير الفعلي: المحفوظ محليًّا فورًا، ثم الصف البعيد (للقراءة فقط) إن وصل.
/// أي فشل يبقي المحفوظ أو الافتراضي؛ لا يمنع عرض الأسعار ولا يكتب شيئًا في الخادم.
class PricingConfigNotifier extends Notifier<PricingConfig> {
  @override
  PricingConfig build() {
    final src = ref.watch(pricingConfigSourceProvider);
    if (src != null) Future<void>.microtask(() => _load(src));
    return ref.watch(pricingBaseConfigProvider);
  }

  Future<void> _load(PricingConfigSource src) async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final cached = PricingConfigParser.fromJsonString(prefs.getString(_pricingConfigPrefsKey));
      if (cached != null && ref.mounted) state = cached;
    } catch (_) {}
    try {
      final row = await src.fetch();
      if (row == null || !ref.mounted) return;
      state = PricingConfigParser.fromJson(row);
      await prefs?.setString(_pricingConfigPrefsKey, jsonEncode(row));
    } catch (_) {
      // الشبكة أو الجدول غير متاحين: نكمل بالمحفوظ أو الافتراضي.
    }
  }
}

final pricingConfigProvider = NotifierProvider<PricingConfigNotifier, PricingConfig>(PricingConfigNotifier.new);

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
/// من الخادم. يُحفظ في SharedPreferences كخريطة {نطاق: لحظة انتهاء}، فاكتساب B لا يمحو
/// منح A ولا العكس، ويرجع كل منح لنطاقه فقط بعد إعادة التشغيل (ضيف لا يمنح مستخدمًا).
/// نسخة في الذاكرة للمنح الحالية تحمي من فشل الحفظ: تبديل الحساب ذهابًا وإيابًا
/// في نفس العملية لا يفقد المنح.
/// حدود معروفة: (1) المستخدم يقدر يعدّل ساعة الجهاز أو يمسح بيانات التطبيق؛ عند التحميل
/// نقصّ الباقي على 12 ساعة من «الآن»، فتأخير الساعة قبل التحميل يعيد فتحًا حتى 12 ساعة.
/// (2) المنح لا يتزامن بين الأجهزة. (3) فشل الحفظ + إعادة تشغيل = فقدان المنح (الأداة
/// ترجع مقفولة، لا مفتوحة). (4) لا مسار إنتاجي يكتبه إلا RewardedCompareRequester بعد
/// ردّ «اكتسب» حقيقي.
class CompareUnlockEndsAt extends Notifier<DateTime?> {
  static const prefsKey = 'compare_unlock_v2';
  final Map<String, DateTime> _mem = {};
  Future<void> _writeChain = Future<void>.value();
  final Map<String, Future<void>> _loads = {};

  /// ينتظر انتهاء قراءة المنح المحفوظ للنطاق الحالي (طلب الإعلان لا يبدأ قبلها،
  /// فلا يُعرض إعلان على أداة مفتوحة أصلًا ولا يُمدَّد منح محفوظ لم يُحمَّل بعد).
  Future<void> ensureLoaded() => _loads[scope] ?? Future<void>.value();

  /// النطاق الذي يُمنح له الآن، يُقرأ من حالة الحساب مباشرة (لا من نسخة مخزنة)،
  /// فلا يتأخر عن تغيّر الحساب حتى لو لم يكن أحد يراقب هذا المزوّد.
  String get scope {
    final uid = ref.read(authProvider).userId;
    return uid == null ? 'guest' : 'user:$uid';
  }

  @override
  DateTime? build() {
    final uid = ref.watch(authProvider.select((a) => a.userId));
    final s = uid == null ? 'guest' : 'user:$uid';
    _loads[s] = _load(s);
    final m = _mem[s];
    return (m != null && m.isAfter(mizanNow())) ? m : null;
  }

  Future<void> _load(String scope) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ends = _parse(prefs.getString(prefsKey))[scope];
      if (ends == null) return;
      final now = mizanNow();
      final cap = now.add(kCompareUnlockWindow);
      final capped = ends.isAfter(cap) ? cap : ends;
      if (!capped.isAfter(now)) return;
      // لا نكتب فوق منح أحدث، ولا نطبّق منح نطاق قديم بعد تبديل الحساب.
      if (this.scope != scope || state != null) return;
      _mem[scope] = capped;
      state = capped;
    } catch (_) {
      // فشل القراءة = مقفل (الأمان قبل الراحة).
    }
  }

  static Map<String, DateTime> _parse(String? raw) {
    final out = <String, DateTime>{};
    if (raw == null) return out;
    try {
      final j = jsonDecode(raw);
      if (j is Map) {
        j.forEach((k, v) {
          if (k is String && v is int) {
            out[k] = DateTime.fromMillisecondsSinceEpoch(v);
          }
        });
      }
    } catch (_) {}
    return out;
  }

  /// لا يستدعيها إلا مسار الاستحقاق الحقيقي (والاختبارات).
  /// نهاية منح نطاق معيّن إن كان معروفًا في الذاكرة (لمنع التمديد المزدوج).
  DateTime? endsFor(String s) => _mem[s];

  void grantUntil(DateTime endsAt) => grantUntilForScope(scope, endsAt);

  /// منح لنطاق محدد (لمكافأة وصلت متأخرة بعد تبديل الحساب): تُحفظ لنطاقها الأصلي،
  /// ولا تظهر في حالة الحساب الحالي إلا لو هو نفس النطاق.
  void grantUntilForScope(String s, DateTime endsAt) {
    _mem[s] = endsAt;
    if (scope == s) {
      state = endsAt;
    }
    _writeChain = _writeChain.then((_) => _persist(s, endsAt));
  }

  /// قراءة-تعديل-كتابة متسلسلة: كل كتابة تدمج منح النطاقات الأخرى الحية ولا تمحوها.
  Future<void> _persist(String scope, DateTime endsAt) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final map = _parse(prefs.getString(prefsKey));
      final now = mizanNow();
      map.removeWhere((_, v) => !v.isAfter(now));
      map[scope] = endsAt;
      await prefs.setString(
        prefsKey,
        jsonEncode({
          for (final e in map.entries) e.key: e.value.millisecondsSinceEpoch,
        }),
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
