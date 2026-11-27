import 'dart:async';

import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/features/intro/launch_intro.dart';
import 'package:mizan/src/theme/tilt.dart';

/// كل الاختبارات تعمل بساعة ثابتة: لا لقطة ولا اختبار يتغير ناتجه بمرور الأيام أو عند منتصف الليل.
/// اختبار يحتاج زمنًا آخر يضبط mizanClock بنفسه ويعيده (انظر clock_test.dart).
final DateTime kTestNow = DateTime.utc(2026, 11, 22, 15, 0);

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  mizanClock = () => kTestNow;
  // لا حساس حقيقي في الاختبارات؛ اختبار الميل يحقن مصدرًا وهميًا صراحةً.
  MizanTilt.hardwareEnabled = false;
  LaunchIntro.startDelay = Duration.zero; // الاختبارات تبدأ الافتتاحية فورًا؛ التأخير سلوك الجهاز فقط
  await testMain();
}
