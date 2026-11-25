import 'package:decimal/decimal.dart';

/// نتيجة قراءة رقم المحوّل: إمّا قيمة مؤكدة، أو فارغ، أو غير مفهوم/ملتبس (لا نخمّن في الفلوس).
enum AmountParseKind { empty, ok, invalid, ambiguous }

class AmountParse {
  const AmountParse(this.kind, [this.value]);
  final AmountParseKind kind;
  final Decimal? value;
}

/// يقبل الأرقام اللاتينية والعربية الهندية (٠-٩ و۰-۹) والفاصلة العربية «٫» للكسر و«٬» للآلاف.
/// الفاصلة اللاتينية «,»: فاصل آلاف فقط لو كانت مجموعات من 3 أرقام (1,000 أو 12,345,678)؛
/// «1,5» أو «1,50» ملتبسة (كسر أوروبي؟) فنرفضها بدل أن نقرأها 15 أو 150 بصمت.
AmountParse parseConverterAmount(String input) {
  var s = input.trim();
  if (s.isEmpty) return const AmountParse(AmountParseKind.empty);
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r >= 0x0660 && r <= 0x0669) {
      b.writeCharCode(0x30 + (r - 0x0660));
    } else if (r >= 0x06F0 && r <= 0x06F9) {
      b.writeCharCode(0x30 + (r - 0x06F0));
    } else if (r == 0x066B) {
      b.write('.'); // ٫ فاصل عشري
    } else if (r == 0x066C) {
      b.write(','); // ٬ فاصل آلاف
    } else {
      b.writeCharCode(r);
    }
  }
  s = b.toString();
  if (!RegExp(r'^[0-9.,]+$').hasMatch(s)) return const AmountParse(AmountParseKind.invalid);
  if (s.contains(',')) {
    final intPart = s.split('.').first;
    final dotCount = '.'.allMatches(s).length;
    if (dotCount > 1) return const AmountParse(AmountParseKind.invalid);
    // فاصلة بعد النقطة العشرية غير مقبولة.
    if (s.contains('.') && s.indexOf(',') > s.indexOf('.')) return const AmountParse(AmountParseKind.invalid);
    final groups = intPart.split(',');
    if (groups.first.isEmpty) return const AmountParse(AmountParseKind.invalid);
    // أول مجموعة تبدأ بصفر (0,500) لا يمكن أن تكون آلافًا: كسر أوروبي بثلاث خانات، فنرفضه كالملتبس.
    if (groups.first.startsWith('0')) return const AmountParse(AmountParseKind.ambiguous);
    final single = groups.length == 2;
    if (single && groups[1].isNotEmpty && groups[1].length <= 2 && !s.contains('.')) {
      return const AmountParse(AmountParseKind.ambiguous);
    }
    final okGroups = groups.first.isNotEmpty &&
        groups.first.length <= 3 &&
        groups.skip(1).every((g) => g.length == 3);
    if (!okGroups) return const AmountParse(AmountParseKind.invalid);
    s = s.replaceAll(',', '');
  }
  final d = Decimal.tryParse(s);
  if (d == null) return const AmountParse(AmountParseKind.invalid);
  return AmountParse(AmountParseKind.ok, d);
}
