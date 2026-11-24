import 'package:flutter/widgets.dart' show IconData;
import 'package:material_ui/material_ui.dart' show Icons;
import 'dart:ui' show TextDirection;
/// لغة الواجهة الحالية للدوال التي لا ترى BuildContext (تنسيق الأرقام والقِدم وأسماء الأصول).
/// يضبطها MizanApp عند كل بناء من إعداد اللغة؛ لا تُحفظ ولا تُستعمل في أي منطق مالي.
class UiLang {
  static bool english = false;

  /// اتجاه نص الواجهة الحالي (للمواضع التي كانت تفرض RTL).
  /// سهم «التالي»: يسار في RTL، يمين في LTR.
  static IconData get chevron => english ? Icons.chevron_right : Icons.chevron_left;

  static TextDirection get dir => english ? TextDirection.ltr : TextDirection.rtl;
}

/// نص واجهة ثنائي اللغة: العربي هو الأصل. للنصوص الثابتة فقط (لا مفاتيح محفوظة ولا بيانات).
String tr(String ar, String en) => UiLang.english ? en : ar;
