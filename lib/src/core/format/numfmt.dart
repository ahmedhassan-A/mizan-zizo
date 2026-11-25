import 'package:mizan/src/core/clock.dart';
import 'package:decimal/decimal.dart';

import '../ui_lang.dart';
import 'package:intl/intl.dart' as intl;

/// شكل الأرقام الذي يختاره المستخدم — الفصل 5.5.
enum MizanNumerals { latn, arab }

/// قاعدة صارمة (5.5): كل رقم يمر عبر formatNumber فقط؛ لا عرض خام.
class MizanFormat {
  MizanFormat(this.numerals);

  final MizanNumerals numerals;

  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';  // l10n-ok: Arabic-Indic digit data for the ar numeral system

  /// تنسيق رقم عشري بفواصل آلاف وخانات عرض ثابتة عند الطلب.
  /// التقريب نصف-لأعلى عند العرض فقط (9.5).
  String number(
    Decimal value, {
    int? decimals,
    bool alwaysSign = false,
  }) {
    final pattern = decimals == null
        ? '#,##0.########'
        : decimals == 0
            ? '#,##0'
            : '#,##0.${List.filled(decimals, '0').join()}';
    final fmt = intl.NumberFormat(pattern, 'en_US');
    var out = fmt.format(double.parse(value.round(scale: decimals ?? 8).toString()));
    if (numerals == MizanNumerals.arab) {
      out = _toArabicDigits(out);
    }
    if (alwaysSign && value > Decimal.zero) out = '+$out';
    return out;
  }

  /// اتجاه العرض عند دقّة خانات الحقل (9.5): ما يُقرب إلى صفر عند دقّة العرض
  /// يُعرض محايدًا — لا إشارة ولا لون اتجاه ولا سهم. يستخدم تقريب number() نفسه
  /// حتى تتفق الإشارة واللون مع المقدار المعروض دائمًا. عرض فقط: القيم الخام
  /// والحسابات والتخزين لا تتغير.
  static int displaySign(Decimal value, {required int decimals}) {
    final r = value.round(scale: decimals);
    if (r > Decimal.zero) return 1;
    if (r < Decimal.zero) return -1;
    return 0;
  }

  /// مبلغ بالجنيه: «3,657 ج» — الأرقام تعزل LTR في الواجهة عبر الثيم.
  String egp(Decimal value, {int decimals = 0}) =>
      UiLang.english ? 'EGP ${number(value, decimals: decimals)}' : '${number(value, decimals: decimals)} ج';  // l10n-ok: Arabic half of the egp display branch (English twin on the same line)

  /// مبلغ محسوب بلا تقريب صامت: الصحيح بلا كسر، وغير الصحيح بخانتين (تقارير الزكاة).
  String egpExact(Decimal value) => egp(value, decimals: value == value.floor() ? 0 : 2);

  /// نسبة مئوية بخانتين (9.5) مثل 0.20% أو +2.10%.
  String percent(Decimal value, {bool alwaysSign = false}) =>
      '${number(value, decimals: 2, alwaysSign: alwaysSign)}%';

  /// تاريخ yyyy/MM/dd بأرقام المستخدم المختارة (بدون فواصل آلاف).
  String dateLabel(DateTime d) {
    final t = '${d.year.toString().padLeft(4, '0')}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
    return numerals == MizanNumerals.arab ? _toArabicDigits(t) : t;
  }

  /// تاريخ ووقت yyyy/MM/dd hh:mm بأرقام المستخدم المختارة.
  String dateTimeLabel(DateTime d) {
    final t = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final time = numerals == MizanNumerals.arab ? _toArabicDigits(t) : t;
    return '${dateLabel(d)} $time';
  }

  String _toArabicDigits(String s) {
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final d = int.tryParse(ch);
      if (d != null) {
        b.write(_arabicDigits[d]);
      } else if (ch == ',') {
        b.write('٬');  // l10n-ok: Arabic thousands-separator data
      } else if (ch == '.') {
        b.write('٫');  // l10n-ok: Arabic decimal-separator data
      } else {
        b.write(ch);
      }
    }
    return b.toString();
  }
}

/// قِدم طابع مصدر: انحراف حتى [kMaxClockSkew] يُعرض «الآن»، وما بعده «وقت المصدر غير صالح» لا «الآن».
String ageLabel(DateTime captured, DateTime now) {
  final age = now.difference(captured);
  if (age < -kMaxClockSkew) return UiLang.english ? 'Invalid source time' : 'وقت المصدر غير صالح';  // l10n-ok: Arabic half of the invalid-source-time branch (English twin on the same line)
  return stalenessText(age);
}

/// نص القِدم (9.9): «الآن»، دقائق، ساعات، ثم أيام. الاستدعاء المباشر يعامل السالب كـ«الآن»؛ استعمل ageLabel لطوابع المصادر.
String stalenessText(Duration age) {
  if (UiLang.english) return _stalenessEn(age);
  final m = age.inMinutes;
  if (m < 1) return 'الآن';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (m == 1) return 'منذ دقيقة';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (m == 2) return 'منذ دقيقتين';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (m < 11) return 'منذ $m دقائق';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (m < 60) return 'منذ $m دقيقة';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  final h = age.inHours;
  if (h == 1) return 'منذ ساعة';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (h == 2) return 'منذ ساعتين';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (h < 11) return 'منذ $h ساعات';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (h < 24) return 'منذ $h ساعة';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  final d = age.inDays;
  if (d == 1) return 'منذ يوم';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (d == 2) return 'منذ يومين';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  if (d < 11) return 'منذ $d أيام';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
  return 'منذ $d يومًا';  // l10n-ok: Arabic staleness branch (Arabic plural forms; English twin _stalenessEn)
}

String _stalenessEn(Duration age) {
  final m = age.inMinutes;
  if (m < 1) return 'Just now';
  if (m < 60) return m == 1 ? '1 minute ago' : '$m minutes ago';
  final h = age.inHours;
  if (h < 24) return h == 1 ? '1 hour ago' : '$h hours ago';
  final d = age.inDays;
  return d == 1 ? '1 day ago' : '$d days ago';
}

/// يعزل مقدارًا موقّعًا (مثل «+9,400 ج») داخل جملة عربية RTL بعلامات LRI/PDI
/// (U+2066..U+2069) حتى تبقى الإشارة قبل الأرقام — مطابقًا لاتفاق التطبيق في
/// القيم المستقلة textDirection: ltr. بلا العزل تُرسَل الإشارة بعد الأرقام في
/// الفقرة RTL (رُصد بصريًا في جولدن المحفظة: «9,400+» بدل «+9,400»).
String ltrIsolate(String s) => '\u2066$s\u2069';
