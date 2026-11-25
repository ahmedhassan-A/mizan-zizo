import 'money/money.dart';
import 'ui_lang.dart';

/// رسالة واضحة لو الإدخال فيه فاصلة ملتبسة (1,5)؛ null غير كده. نفس سياسة المحوّل: الكسر بنقطة والفاصلة للآلاف فقط.
String? ambiguousCommaError(String raw) => hasAmbiguousComma(raw)
    ? tr('الفاصلة ملتبسة: اكتب الكسر بنقطة (1.5) من غير فواصل آلاف', 'Ambiguous comma: write decimals with a dot (1.5) and no thousands separators')
    : null;
