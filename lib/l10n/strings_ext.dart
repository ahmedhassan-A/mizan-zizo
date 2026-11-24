export 'app_localizations.dart';
import 'package:flutter/widgets.dart';

import 'app_localizations.dart';
import 'app_localizations_ar.dart';

/// وصول آمن للنصوص: لو لم تُركَّب حزمة الترجمة (اختبارات تبني MaterialApp بنفسها) يرجع للعربية.
extension MizanStrings on BuildContext {
  AppStrings get t => Localizations.of<AppStrings>(this, AppStrings) ?? AppStringsAr();
}
