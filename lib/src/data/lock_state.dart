import '../core/ui_lang.dart';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// قفل التطبيق (19.5): حماية عرض محلية اختيارية، وليست بديلًا عن تشفير البيانات.
///
/// - الرقم السري لا يُحفظ نصًا صريحًا أبدًا: نحفظ ملحًا عشوائيًا + اشتقاق
///   PBKDF2-HMAC-SHA256 بمئة ألف جولة (انظر hashPin وkPinKdfIterations بالأسفل)
///   داخل التخزين الآمن للمنصة (Keychain على iOS، EncryptedSharedPreferences/Keystore
///   على Android).
/// - محاولات خاطئة متكررة تُقيَّد بقفل مؤقت متصاعد.
/// - التمكين والمهلة يُحفظان في SharedPreferences (ليست سرية).
enum LockTimeout { immediate, fiveMinutes }

extension LockTimeoutX on LockTimeout {
  Duration get duration => switch (this) {
        LockTimeout.immediate => Duration.zero,
        LockTimeout.fiveMinutes => const Duration(minutes: 5),
      };

  String get labelAr => switch (this) {
        LockTimeout.immediate => 'فورًا عند الإغلاق',  // l10n-ok: Arabic label data; English twin in the label getter via UiLang
        LockTimeout.fiveMinutes => 'بعد 5 دقائق',  // l10n-ok: Arabic label data; English twin in the label getter via UiLang
      };

  /// تسمية بلغة الواجهة الحالية.
  String get label => UiLang.english
      ? switch (this) {
          LockTimeout.immediate => 'Immediately on close',
          LockTimeout.fiveMinutes => 'After 5 minutes',
        }
      : labelAr;
}

class LockState {
  const LockState({
    this.enabled = false,
    this.timeout = LockTimeout.immediate,
    this.hasPin = false,
    this.failedAttempts = 0,
    this.lockedOutUntil,
    this.isLocked = false,
    this.credentialMissing = false,
  });

  final bool enabled;
  final LockTimeout timeout;

  /// هل يوجد رقم سري محفوظ في التخزين الآمن؟
  final bool hasPin;
  final int failedAttempts;
  final DateTime? lockedOutUntil;

  /// حالة العرض الحالية: هل الشاشة مقفلة الآن؟
  final bool isLocked;

  /// القفل مفعّل لكن لا رقم محفوظ في التخزين الآمن (مفاتيح الجهاز اتمسحت أو استرجاع على جهاز آخر). نبقى مقفولين ولا نمسح شيئًا:
  /// لا فتح بلا رقم ولا مسح صامت. الاسترجاع يحتاج مسارًا موثقًا (قرار منتج مفتوح).
  final bool credentialMissing;

  bool get isLockedOut {
    final until = lockedOutUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  Duration get lockoutRemaining {
    final until = lockedOutUntil;
    if (until == null) return Duration.zero;
    final d = until.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  LockState copyWith({
    bool? enabled,
    LockTimeout? timeout,
    bool? hasPin,
    int? failedAttempts,
    DateTime? lockedOutUntil,
    bool clearLockedOutUntil = false,
    bool? isLocked,
    bool? credentialMissing,
  }) =>
      LockState(
        enabled: enabled ?? this.enabled,
        timeout: timeout ?? this.timeout,
        hasPin: hasPin ?? this.hasPin,
        failedAttempts: failedAttempts ?? this.failedAttempts,
        lockedOutUntil: clearLockedOutUntil ? null : (lockedOutUntil ?? this.lockedOutUntil),
        isLocked: isLocked ?? this.isLocked,
        credentialMissing: credentialMissing ?? this.credentialMissing,
      );
}

/// قاعدة تقييد المحاولات (19.5): بعد كل 5 محاولات خاطئة متتالية تتضاعف مدة الحظر.
/// 5 → 30 ثانية، 10 → دقيقة، 15 → دقيقتان، وهكذا بحد أقصى 30 دقيقة.
Duration lockoutForFailedAttempts(int failed) {
  if (failed < 5) return Duration.zero;
  final steps = failed ~/ 5; // 1, 2, 3, ...
  final seconds = 30 * (1 << (steps - 1).clamp(0, 10)); // 30, 60, 120, ...
  return Duration(seconds: seconds > 1800 ? 1800 : seconds);
}

/// عدد جولات PBKDF2-HMAC-SHA256. الرقم السري منخفض الإنتروبيا (4-8 أرقام)،
/// فمشتّت سريع واحد لا يكفي: الجولات الكثيرة تُبطئ التخمين المكثف بصدق.
const int kPinKdfIterations = 100000;

/// اشتقاق بطيء PBKDF2-HMAC-SHA256 (كتلة واحدة، dkLen=32) — لا نص صريح ولا تجزئة سريعة.
/// الصيغة المخزنة: `pbkdf2sha256$iterations$base64(derive)`
String hashPin(String pin, List<int> salt, {int iterations = kPinKdfIterations}) {
  final hmac = Hmac(sha256, utf8.encode(pin));
  var u = hmac.convert(<int>[...salt, 0, 0, 0, 1]).bytes;
  final result = List<int>.from(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < result.length; j++) {
      result[j] ^= u[j];
    }
  }
  return 'pbkdf2sha256\$$iterations\$${base64Encode(result)}';
}

/// التحقق بمطابقة الصيغة المخزنة كاملة (تشمل عدد الجولات) مع إعادة الاشتقاق.
bool verifyPinHash(String pin, List<int> salt, String stored) {
  final parts = stored.split('\$');
  if (parts.length != 3 || parts[0] != 'pbkdf2sha256') return false;
  final iterations = int.tryParse(parts[1]);
  if (iterations == null || iterations <= 0 || iterations > 1000000) return false;
  return hashPin(pin, salt, iterations: iterations) == stored;
}

List<int> randomSalt([int length = 16]) {
  final rnd = Random.secure();
  return List<int>.generate(length, (_) => rnd.nextInt(256));
}

class LockController extends Notifier<LockState> {
  static const _kEnabled = 'lock.enabled';
  static const _kTimeout = 'lock.timeout';
  static const _kSalt = 'lock.salt_b64';
  static const _kHash = 'lock.pin_sha256';
  static const _kFailed = 'lock.failed';
  static const _kLockedOutUntil = 'lock.locked_out_until_ms';

  final FlutterSecureStorage _secure;

  LockController({FlutterSecureStorage? secureStorage})
      : _secure = secureStorage ?? const FlutterSecureStorage();

  bool _disposed = false;

  // قفل بساعة رتيبة (Stopwatch) داخل العملية: تقديم ساعة الجهاز لا يختصره. بعد إعادة تشغيل التطبيق يبقى قفل الساعة الجدارية المحفوظ
  // + عدّاد المحاولات المحفوظ (لا يُصفَّر بمرور الوقت)؛ فتقديم الساعة مع إعادة التشغيل يوفّر الانتظار فقط ولا يصفّر المحاولات.
  final Stopwatch _monoSw = Stopwatch();
  Duration _monoLock = Duration.zero;
  Duration get _monoRemaining {
    final r = _monoLock - _monoSw.elapsed;
    return r.isNegative ? Duration.zero : r;
  }

  @override
  LockState build() {
    _disposed = false;
    ref.onDispose(() => _disposed = true);
    _load();
    return const LockState();
  }

  Future<void> _load() async {
    if (_disposed) return;
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_kEnabled) ?? false;
    final t = prefs.getString(_kTimeout);
    final timeout = t == LockTimeout.fiveMinutes.name ? LockTimeout.fiveMinutes : LockTimeout.immediate;
    // فشل التخزين الآمن (منصة غير مدعومة/اختبار) يُعامَل كـ«لا رقم سري» بدل كسر التطبيق.
    String? hash;
    var readFailed = false;
    var failed = 0;
    int? untilMs;
    try {
      hash = await _secure.read(key: _kHash);
      failed = int.tryParse(await _secure.read(key: _kFailed) ?? '') ?? 0;
      untilMs = int.tryParse(await _secure.read(key: _kLockedOutUntil) ?? '');
    } on Exception {
      hash = null;
      readFailed = true;
    }
    // القفل مفعّل لكن تعذّرت قراءة الرقم المخزّن: نبقى مقفولين (لا نفتح عند عطل التخزين).
    // المحاولة التالية في verifyPin تعيد القراءة، فيعود الفتح بالرقم الصحيح متى عاد التخزين.
    // وكذلك لو القراءة نجحت لكن الرقم غير موجود والقفل مفعّل: إعدادات القفل (SharedPreferences) قد تُستعاد أو تبقى بينما مفاتيح الجهاز
    // (Keystore) اتمسحت. فتح التطبيق هنا = فشل مفتوح. نبقى مقفولين ونعلّم الحالة بدل المسح الصامت.
    final credentialMissing = enabled && !readFailed && hash == null;
    final failClosed = (enabled && readFailed) || credentialMissing;
    if (_disposed) return;
    state = state.copyWith(
      enabled: enabled,
      timeout: timeout,
      hasPin: hash != null || failClosed,
      failedAttempts: failed,
      lockedOutUntil: untilMs == null ? null : DateTime.fromMillisecondsSinceEpoch(untilMs),
      // قفل مفعّل + رقم محفوظ = التطبيق يفتح مقفولًا بعد إعادة التشغيل (لا تجاوز بإعادة الفتح).
      isLocked: enabled && (hash != null || failClosed),
      credentialMissing: credentialMissing,
    );
  }

  /// إنشاء/تغيير الرقم السري وتفعيل القفل.
  Future<void> setPinAndEnable(String pin) async {
    final salt = randomSalt();
    await _secure.write(key: _kSalt, value: base64Encode(salt));
    await _secure.write(key: _kHash, value: hashPin(pin, salt));
    await _secure.write(key: _kFailed, value: '0');
    await _secure.delete(key: _kLockedOutUntil);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, true);
    state = state.copyWith(
      enabled: true,
      hasPin: true,
      failedAttempts: 0,
      clearLockedOutUntil: true,
      isLocked: false,
    );
  }

  /// إيقاف القفل: يحذف الرقم السري وكل بيانات القفل.
  Future<void> disable() async {
    await _secure.delete(key: _kSalt);
    await _secure.delete(key: _kHash);
    await _secure.delete(key: _kFailed);
    await _secure.delete(key: _kLockedOutUntil);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabled, false);
    state = const LockState(enabled: false);
  }

  Future<void> setTimeout(LockTimeout timeout) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kTimeout, timeout.name);
    state = state.copyWith(timeout: timeout);
  }

  /// يُقفل التطبيق الآن إن كان القفل مفعّلًا.
  void lockNow() {
    if (state.enabled && state.hasPin) {
      state = state.copyWith(isLocked: true);
    }
  }

  /// يُستدعى عند العودة للمقدمة بعد الخلفية؛ يقفل لو تجاوزت المدة المهلة.
  void onResumedAfterBackground(Duration away) {
    if (!state.enabled || !state.hasPin) return;
    // مدة سالبة = الساعة رجعت للوراء أثناء الخلفية: لا نثق بها ونقفل.
    if (away.isNegative || away >= state.timeout.duration) {
      state = state.copyWith(isLocked: true);
    }
  }

  /// التحقق من الرقم السري. يطبّق تقييد المحاولات.
  /// يرجع true عند النجاح. عند الفشل يحدّث الحالة (عدّاد + حظر مؤقت).
  Future<bool> verifyPin(String pin) async {
    final mono = _monoRemaining;
    if (mono > Duration.zero) {
      if (!state.isLockedOut) state = state.copyWith(lockedOutUntil: DateTime.now().add(mono));
      return false;
    }
    if (state.isLockedOut) return false;
    String? saltB64;
    String? storedHash;
    try {
      saltB64 = await _secure.read(key: _kSalt);
      storedHash = await _secure.read(key: _kHash);
    } on Exception {
      return false; // تعذّر التحقق: لا فتح، ولا يُحتسب فشلًا للمستخدم.
    }
    if (saltB64 == null || storedHash == null) return false;
    final salt = base64Decode(saltB64);
    if (verifyPinHash(pin, salt, storedHash)) {
      await _secure.write(key: _kFailed, value: '0');
      await _secure.delete(key: _kLockedOutUntil);
      state = state.copyWith(
        failedAttempts: 0,
        clearLockedOutUntil: true,
        isLocked: false,
      );
      return true;
    }
    final failed = state.failedAttempts + 1;
    final lockout = lockoutForFailedAttempts(failed);
    DateTime? until;
    if (lockout > Duration.zero) {
      until = DateTime.now().add(lockout);
      _monoLock = lockout;
      _monoSw
        ..reset()
        ..start();
      await _secure.write(key: _kLockedOutUntil, value: until.millisecondsSinceEpoch.toString());
    }
    await _secure.write(key: _kFailed, value: '$failed');
    state = state.copyWith(failedAttempts: failed, lockedOutUntil: until);
    return false;
  }

  /// نجاح المصادقة البيومترية: يفتح القفل ويصفّر العدّاد.
  Future<void> unlockWithBiometrics() async {
    await _secure.write(key: _kFailed, value: '0');
    await _secure.delete(key: _kLockedOutUntil);
    state = state.copyWith(failedAttempts: 0, clearLockedOutUntil: true, isLocked: false);
  }

  // «نسيت الرقم السري»: لا استعادة محلية (19.5)، ومسح القفل بلا إعادة مصادقة موثقة
  // يفتح بيانات المحفظة لأي حامل للجهاز — لذلك لا توجد هنا أي وظيفة مسح غير مشروطة.
  // الاسترجاع الحقيقي ينتظر تسجيل الدخول الفعلي: بعد تحقق ناجح من الحساب يجوز disable()
}

final lockProvider = NotifierProvider<LockController, LockState>(LockController.new);
