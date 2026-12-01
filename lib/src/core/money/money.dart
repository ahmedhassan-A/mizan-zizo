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
  final s = raw.trim().replaceAll('٬', ',').replaceAll('٫', '.');  // l10n-ok: parser accepts Arabic separators as INPUT data, not display text
  if (s.isEmpty) return null;
  // حوّل الأرقام العربية-الهندية لغربية قبل البوابة.
  final western = _toWesternDigits(s);
  if (western.contains(',') && !_commaIsThousandsOnly(western)) return null;
  final cleaned = western.replaceAll(',', '');
  if (!_plainDecimal.hasMatch(cleaned)) return null;
  final d = Decimal.tryParse(cleaned);
  if (d == null || d < zero) return null;
  if (max != null && d > max) return null;
  if (maxScale != null && d.scale > maxScale) return null;
  return d;
}

/// الفاصلة اللاتينية فاصل آلاف فقط: أول مجموعة 1-3 أرقام والباقي 3 بالضبط، ولا فاصلة بعد النقطة.
/// «1,5» و«1,50» ملتبسة (كسر أوروبي؟) فتُرفض بدل أن تُقرأ 15 أو 150 بصمت (نفس سياسة المحوّل).
bool _commaIsThousandsOnly(String s) {
  final dot = s.indexOf('.');
  if (dot >= 0 && s.indexOf(',') > dot) return false;
  final groups = (dot >= 0 ? s.substring(0, dot) : s).split(',');
  // أول مجموعة تبدأ بصفر (0,500) لا يمكن أن تكون آلافًا: كسر أوروبي مكتوب بثلاث خانات.
  if (groups.first.startsWith('0')) return false;
  return groups.first.isNotEmpty && groups.first.length <= 3 && groups.skip(1).every((g) => g.length == 3);
}

/// صحيح لو الإدخال فيه فاصلة لاتينية لا تُقرأ كفاصل آلاف سليم: للتنبيه برسالة واضحة بدل «غير مظبوط».
bool hasAmbiguousComma(String raw) {
  final s = raw.trim().replaceAll('٬', ',');  // l10n-ok: Arabic thousands separator as input data
  final western = _toWesternDigits(s.replaceAll('٫', '.'));  // l10n-ok: Arabic decimal separator as input data
  return western.contains(',') && !_commaIsThousandsOnly(western);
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

/// Upper bounds for typed amounts. The server columns are numeric(18,6), so anything at or above 1e12 is rejected by
/// Postgres and would fail every later sync of that row. These limits keep a typo local and visible.
final Decimal kMaxMoneyInput = Decimal.parse('999999999');
final Decimal kMaxGramsInput = Decimal.fromInt(100000);

/// Money typed by the user: strict gate, up to 6 decimals, below [kMaxMoneyInput]. Zero allowed.
Decimal? parseMoneyInput(String raw) => parsePositiveDecimal(raw, max: kMaxMoneyInput, maxScale: 6);

/// Grams typed by the user: strict gate, above zero, up to 6 decimals, at most [kMaxGramsInput].
Decimal? parseGramsInput(String raw) => parseGreaterThanZero(raw, max: kMaxGramsInput, maxScale: 6);

Decimal? tryDecimal(String s) => Decimal.tryParse(s);

/// قسمة آمنة: null عند مقام صفري بدل الانفجار.
Decimal? safeDiv(Decimal a, Decimal b) => b == zero ? null : (a / b).toDecimal(scaleOnInfinitePrecision: 28);

Decimal pctOf(Decimal part, Decimal whole) => ((part / whole).toDecimal(scaleOnInfinitePrecision: 28) * hundred);
