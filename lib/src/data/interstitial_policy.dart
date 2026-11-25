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

/// سياسة تكرار الإعلان البيني. ما قاله المالك فعلًا (واتساب 22 نوفمبر 01:02 و01:04):
/// إعلانات من أول إطلاق عبر Google، «بشكل معقول ميطلعش كل شوية»، وبعد عرض «إعلان بيني
/// محدود في فواصل طبيعية بعيد عن إدخال البيانات والزكاة والاسترجاع» ردّ «تمام كدا خلصنا من دا».
/// لم يُعتمد أي رقم: الدقائق وحدّ الجلسة أدناه افتراضات تنفيذية مؤقتة مني، لا قرار مالك،
/// ولا تصلح كوعد منتج. منطق خالص بلا SDK ولا UI: لا يعرض شيئًا، فقط يجيب «مسموح أم لا».
/// لا يوجد مصدر إعلان مربوط بعد.
class InterstitialPolicy {
  InterstitialPolicy({
    this.minGap = const Duration(minutes: 10),
    this.maxPerSession = 3,
    this.firstAdDelay = const Duration(minutes: 3),
    required this.sessionStart,
  });

  final Duration minGap;
  final int maxPerSession;
  final Duration firstAdDelay;
  final DateTime sessionStart;
  DateTime? _lastShown;
  int _shown = 0;

  bool canShow(DateTime now, AdContext context) {
    if (context != AdContext.naturalBreak) return false;
    if (_shown >= maxPerSession) return false;
    if (now.difference(sessionStart) < firstAdDelay) return false;
    final last = _lastShown;
    if (last != null && now.difference(last) < minGap) return false;
    return true;
  }

  /// يُستدعى بعد عرض فعلي فقط.
  void recordShown(DateTime now) {
    _lastShown = now;
    _shown++;
  }
}
