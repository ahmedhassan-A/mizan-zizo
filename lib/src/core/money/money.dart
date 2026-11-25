import 'package:decimal/decimal.dart';

/// قواعد النقود والأرقام الحديدية — الفصل 9.11.
/// كل الحساب بـ Decimal بدقة 28 خانة؛ لا عدد عائم في طريق المال.
final Decimal zero = Decimal.zero;
final Decimal one = Decimal.one;
final Decimal hundred = Decimal.fromInt(100);

final _plainDecimal = RegExp(r'^\d+(\.\d+)?$');

/// بوابة تحقق عشرية للمدخلات (9.11 بند 4):
/// ترفض الصيغة العلمية (1e9)، السالب، والفارغ، وأي شكل غير «أرقام.أرقام».
Decimal? parsePositiveDecimal(String raw, {Decimal? max, int? maxScale}) {
  final s = raw.trim().replaceAll(',', '').replaceAll('٬', '').replaceAll('٫', '.');  // l10n-ok: parser accepts Arabic separators as INPUT data, not display text
  if (s.isEmpty) return null;
  // حوّل الأرقام العربية-الهندية لغربية قبل البوابة.
  final western = _toWesternDigits(s);
  if (!_plainDecimal.hasMatch(western)) return null;
  final d = Decimal.tryParse(western);
  if (d == null || d < zero) return null;
  if (max != null && d > max) return null;
  if (maxScale != null && d.scale > maxScale) return null;
  return d;
}

/// مثل [parsePositiveDecimal] لكن الصفر مرفوض (أكبر من صفر فعلًا): للوزن والسعر والحد.
Decimal? parseGreaterThanZero(String raw, {Decimal? max, int? maxScale}) {
  final d = parsePositiveDecimal(raw, max: max, maxScale: maxScale);
  return d == null || d == zero ? null : d;
}

String _toWesternDigits(String s) {
  const arabic = '٠١٢٣٤٥٦٧٨٩';  // l10n-ok: Arabic-Indic digit data for input parsing
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = arabic.indexOf(ch);
    b.write(i >= 0 ? '$i' : ch);
  }
  return b.toString();
}

Decimal? tryDecimal(String s) => Decimal.tryParse(s);

/// قسمة آمنة: null عند مقام صفري بدل الانفجار.
Decimal? safeDiv(Decimal a, Decimal b) => b == zero ? null : (a / b).toDecimal(scaleOnInfinitePrecision: 28);

Decimal pctOf(Decimal part, Decimal whole) => ((part / whole).toDecimal(scaleOnInfinitePrecision: 28) * hundred);
