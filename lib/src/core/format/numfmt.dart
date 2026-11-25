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

  static const _arabicDigits = '٠١٢٣٤٥٦٧٨٩';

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

  /// مبلغ بالجنيه: «3,657 ج» — الأرقام تعزل LTR في الواجهة عبر الثيم.
  String egp(Decimal value, {int decimals = 0}) =>
      UiLang.english ? 'EGP ${number(value, decimals: decimals)}' : '${number(value, decimals: decimals)} ج';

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
        b.write('٬');
      } else if (ch == '.') {
        b.write('٫');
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
  if (age < -kMaxClockSkew) return UiLang.english ? 'Invalid source time' : 'وقت المصدر غير صالح';
  return stalenessText(age);
}

/// نص القِدم (9.9): «الآن»، دقائق، ساعات، ثم أيام. الاستدعاء المباشر يعامل السالب كـ«الآن»؛ استعمل ageLabel لطوابع المصادر.
String stalenessText(Duration age) {
  if (UiLang.english) return _stalenessEn(age);
  final m = age.inMinutes;
  if (m < 1) return 'الآن';
  if (m == 1) return 'منذ دقيقة';
  if (m == 2) return 'منذ دقيقتين';
  if (m < 11) return 'منذ $m دقائق';
  if (m < 60) return 'منذ $m دقيقة';
  final h = age.inHours;
  if (h == 1) return 'منذ ساعة';
  if (h == 2) return 'منذ ساعتين';
  if (h < 11) return 'منذ $h ساعات';
  if (h < 24) return 'منذ $h ساعة';
  final d = age.inDays;
  if (d == 1) return 'منذ يوم';
  if (d == 2) return 'منذ يومين';
  if (d < 11) return 'منذ $d أيام';
  return 'منذ $d يومًا';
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
