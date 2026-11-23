// اختبار حي لأهداف العيار: عميل Supabase الحقيقي + SyncEngine الحقيقي، جهازان لحساب تجريبي معزول.
// يُتخطى افتراضيًّا. التشغيل: SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, TEST_A_EMAIL, TEST_PASSWORD_FILE.
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/supabase_remote_store.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final env = Platform.environment;
  final url = env['SUPABASE_URL'];
  final key = env['SUPABASE_PUBLISHABLE_KEY'];
  final ea = env['TEST_A_EMAIL'];
  final pwFile = env['TEST_PASSWORD_FILE'];
  final enabled = url != null && key != null && ea != null && pwFile != null;

  test('هدف عيار وهدف قديم: يعبران الخادم بين جهازين دون تحويل ولا تعارض', () async {
    HttpOverrides.global = null;
    final pw = File(pwFile!).readAsStringSync().trim();
    final c = SupabaseClient(url!, key!);
    final r = await c.auth.signInWithPassword(email: ea!, password: pw);
    final owner = 'u:${r.user!.id}';
    final store = SupabaseRemoteStore(c);
    PortfolioDb open() {
      final d = PortfolioDb.openAt(':memory:', ownerId: owner);
      AlertsDb.sharingConnection(d.connection, ownerId: owner);
      return d;
    }

    SyncEngine eng(PortfolioDb d) => SyncEngine(db: d.connection, ownerId: owner, remote: store);
    int n(PortfolioDb d, String sql) => d.connection.select(sql).first.values.first as int;
    final d1 = open();
    final d2 = open();
    try {
      d1.upsertGoal(Goal(id: 'lg-asset', metal: 'GOLD', assetCode: 'GOLD_21', targetGrams: Decimal.parse('50'), name: 'عيار'));
      d1.upsertGoal(Goal(id: 'lg-legacy', metal: 'GOLD', targetGrams: Decimal.parse('10'), name: 'قديم'));
      final s1 = await eng(d1).sync();
      expect(s1.failures, isEmpty);
      expect(s1.pushed, 2);
      final s2 = await eng(d2).sync();
      expect(s2.failures, isEmpty);
      final g2 = {for (final g in d2.loadGoals()) g.id: g};
      expect(g2['lg-asset']!.assetCode, 'GOLD_21');
      expect(g2['lg-legacy']!.assetCode, isNull);
      expect(g2['lg-legacy']!.isLegacyMetalGoal, isTrue);
      // تعديل الوزن على جهاز 2 يحافظ على العيار ويصل جهاز 1.
      d2.upsertGoal(Goal(id: 'lg-asset', metal: 'GOLD', assetCode: 'GOLD_21', targetGrams: Decimal.parse('60'), name: 'عيار'));
      final s3 = await eng(d2).sync();
      expect(s3.failures, isEmpty);
      final s4 = await eng(d1).sync();
      expect(s4.failures, isEmpty);
      final g1 = {for (final g in d1.loadGoals()) g.id: g};
      expect(g1['lg-asset']!.assetCode, 'GOLD_21');
      expect(g1['lg-asset']!.targetGrams, Decimal.parse('60'));
      expect(g1['lg-legacy']!.assetCode, isNull);
      expect(n(d1, 'SELECT COUNT(*) FROM sync_conflicts'), 0);
      expect(n(d2, 'SELECT COUNT(*) FROM sync_conflicts'), 0);
      // تنظيف: حذف الهدفين من الخادم بشاهد حذف.
      d1.removeGoal('lg-asset');
      d1.removeGoal('lg-legacy');
      expect((await eng(d1).sync()).failures, isEmpty);
    } finally {
      d1.close();
      d2.close();
    }
  }, skip: enabled ? false : 'يحتاج SUPABASE_URL وغيرها (حساب تجريبي معزول)');
}
