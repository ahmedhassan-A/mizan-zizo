import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

// حراسة مصدرية لإعدادات الإصدار (لا بناء أصلي هنا): مراجعة مستقلة وجدت INTERNET غائبًا عن manifest الرئيسي
// وتوقيع الإصدار بمفتاح debug والنسخ الاحتياطي التلقائي مفعّلًا.
void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  test('INTERNET في manifest الرئيسي (لا يكفي manifest الـdebug)', () {
    expect(manifest, contains('android.permission.INTERNET'));
  });
  test('النسخ الاحتياطي التلقائي مقفل ومعه قواعد الاستثناء للإصدارين', () {
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    for (final f in ['backup_rules.xml', 'data_extraction_rules.xml']) {
      final x = File('android/app/src/main/res/xml/$f').readAsStringSync();
      expect(x, contains('domain="sharedpref"'));
      expect(x, contains('domain="database"'));
    }
  });
  test('لا توقيع للإصدار بمفتاح debug', () {
    // مفتاح debug مسموح في موضع واحد فقط: بناء profile التجريبي (PROFILE_SAMPLE)، ولا يمسّ release أبدًا.
    expect('getByName("debug")'.allMatches(gradle).length, 1);
    final i = gradle.indexOf('getByName("debug")');
    expect(gradle.lastIndexOf('getByName("profile")', i), greaterThan(gradle.indexOf('release {')));
    expect(gradle.lastIndexOf('if (profileSampleBuild)', i), greaterThan(gradle.lastIndexOf('getByName("profile")', i)));
    expect(gradle, contains('key.properties'));
  });
  test('لا مكوّن مُصدَّر غير المشغّل الرئيسي', () {
    final exported = RegExp('android:exported="true"').allMatches(manifest).length;
    expect(exported, 1);
  });
  test('google-services مشروط بوجود الملف وprofile المدمج لا يُنشأ من جديد (AGP 9)', () {
    expect(gradle, contains('if (hasGoogleServices) apply(plugin = "com.google.gms.google-services")'));
    expect(gradle.contains('create("profile")'), isFalse);
  });
  test('compileSdk 37 (androidx.core 1.19 يشترطه؛ قالب Flutter يعطي 36)', () {
    expect(gradle, contains('compileSdk = 37'));
  });
}
