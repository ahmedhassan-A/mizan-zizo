import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// يثبّت إعداد verify_jwt لكل دالة في المستودع ويربطه بمنطق الاستدعاء الفعلي:
/// أي تغيير صامت في أحد الملفات يكسر هذا الاختبار. مصدر فقط؛ الإعداد الحي يُقرأ من المشروع.
void main() {
  String read(String p) => File(p).readAsStringSync();
  final cfg = read('supabase/config.toml');

  bool? verifyJwt(String fn) {
    final m = RegExp('\\[functions\\.${RegExp.escape(fn)}\\]\\s*\\n\\s*verify_jwt\\s*=\\s*(true|false)').firstMatch(cfg);
    return m == null ? null : m.group(1) == 'true';
  }

  test('كل دالة منشورة لها قسم verify_jwt صريح', () {
    final dirs = Directory('supabase/functions').listSync().whereType<Directory>().map((d) => d.uri.pathSegments.where((s) => s.isNotEmpty).last).toList()..sort();
    expect(dirs, ['gold-ohlc-daily', 'push-alerts']);
    for (final d in dirs) {
      expect(verifyJwt(d), isNotNull, reason: '$d needs an explicit verify_jwt');
    }
  });

  test('gold-ohlc-daily: JWT مفعّل كمرشّح للطلبات المشوّهة فقط (مفتاح anon عام وليس مصادقة)، والدالة بلا سر ذاتي ويستدعيها cron بمفتاح anon', () {
    expect(verifyJwt('gold-ohlc-daily'), isTrue);
    final fn = read('supabase/functions/gold-ohlc-daily/index.ts');
    expect(fn.contains('x-push-secret'), isFalse);
    expect(fn.contains('push_cron_ok'), isFalse); // لا مصادقة ذاتية؛ الحماية الفعلية حدود الدالة أدناه لا البوابة
    expect(fn.contains('claim_gold_ohlc_day'), isTrue); // مطالبة ذرّية
    expect(fn.contains('already_stored'), isTrue); // idempotent
    final cron = read('supabase/ops/gold_ohlc_cron.sql');
    expect(cron.contains("'Authorization','Bearer <ANON_KEY>'"), isTrue);
    expect(cron.contains('<ANON_KEY>') && !RegExp(r'eyJ[A-Za-z0-9_-]{20,}').hasMatch(cron), isTrue); // لا مفتاح حقيقي
  });

  test('push-alerts: JWT معطّل لأن الوضعين يصادقان ذاتيًّا', () {
    expect(verifyJwt('push-alerts'), isFalse);
    final fn = read('supabase/functions/push-alerts/index.ts');
    expect(fn.contains('auth.getUser'), isTrue); // challenge
    expect(fn.contains('push_cron_ok'), isTrue); // evaluate
    expect(fn.contains('is_anonymous'), isTrue);
    final cron = read('supabase/ops/push_alerts_cron.sql');
    expect(cron.contains("'x-push-secret'"), isTrue);
    expect(cron.contains('Authorization'), isFalse);
  });
}
