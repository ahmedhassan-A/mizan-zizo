/// أين المستخدم الآن. الإعلان البيني يظهر فقط عند فاصل طبيعي ([naturalBreak]).
enum AdContext {
  naturalBreak,
  dataEntry,
  zakat,
  restore,
  backup,
  signIn,
  accountDeletion,
}

/// سياسة تكرار الإعلان البيني. التسلسل الفعلي (واتساب 22 نوفمبر):
/// 01:02:54 المالك: إعلانات من أول إطلاق عبر Google، «بشكل معقول ميطلعش كل شوية».
/// 01:03:05 أنا: إعلان بملء الشاشة بلا قطع متكرر، وليس أثناء تسجيل الممتلكات أو حساب الزكاة
///   أو استرجاع نسخة. 01:04:29 المالك ردّ على ذلك: «تمام كدا خلصنا من دا».
/// 01:04:38 (مُختَم بعد ردّه): اقتراحي لإعلان
///   بيني محدود في فواصل طبيعية على AdMob. لم يُعتمد صراحة بنصه.
/// لم يُعتمد أي رقم: الدقائق وحدّ الجلسة أدناه افتراضات تنفيذية مؤقتة مني، لا قرار مالك،
/// ولا تصلح وعدًا للمنتج. منطق خالص بلا SDK ولا UI: يجيب «مسموح أم لا» فقط.
/// لا يوجد مصدر إعلان مربوط بعد.
class InterstitialPolicy {
  InterstitialPolicy({
    this.minGap = const Duration(minutes: 10),
    this.maxPerSession = 3,
    this.firstAdDelay = const Duration(minutes: 3),
    this.minActions = 0,
    required this.sessionStart,
  });

  /// أقل عدد «أفعال ذات معنى» منذ آخر إعلان (أو بداية الجلسة) قبل السماح بالإعلان.
  final int minActions;
  int _actions = 0;

  void recordAction() => _actions++;

  final Duration minGap;
  final int maxPerSession;
  final Duration firstAdDelay;
  final DateTime sessionStart;
  DateTime? _lastShown;
  int _shown = 0;

  bool canShow(DateTime now, AdContext context) {
    if (context != AdContext.naturalBreak) return false;
    if (_shown >= maxPerSession) return false;
    if (_actions < minActions) return false;
    if (now.difference(sessionStart) < firstAdDelay) return false;
    final last = _lastShown;
    if (last != null && now.difference(last) < minGap) return false;
    return true;
  }

  /// يُستدعى بعد عرض فعلي فقط.
  void recordShown(DateTime now) {
    _lastShown = now;
    _shown++;
    _actions = 0;
  }
}
