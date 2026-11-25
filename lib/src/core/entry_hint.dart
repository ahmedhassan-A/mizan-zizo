import 'money/money.dart';
import 'ui_lang.dart';

/// رسالة واضحة لو الإدخال فيه فاصلة ملتبسة (1,5)؛ null غير كده. نفس سياسة المحوّل: الكسر بنقطة والفاصلة للآلاف فقط (1,500 مقبولة).
String? ambiguousCommaError(String raw) => hasAmbiguousComma(raw)
    ? tr('الكسر بنقطة (1.5)، والفاصلة للآلاف فقط (1,500)', 'Write decimals with a dot (1.5); a comma is only for thousands (1,500)')
    : null;

/// خطأ إدخال لحقل رقمي اختياري: ملتبس بفاصلة، أو غير رقم. الفارغ ليس خطأ (يبقى معناه كما هو).
String? entryError(String raw) {
  final amb = ambiguousCommaError(raw);
  if (amb != null) return amb;
  if (raw.trim().isEmpty) return null;
  return parsePositiveDecimal(raw) == null ? tr('اكتب رقمًا صحيحًا', 'Enter a valid number') : null;
}

/// true لو أي حقل غير فارغ ومرفوض: النتيجة لا تُحسب ولا تُحفظ ولا تُشارك على أرقام مُهملة بصمت.
bool anyEntryError(Iterable<String> raws) => raws.any((r) => entryError(r) != null);
