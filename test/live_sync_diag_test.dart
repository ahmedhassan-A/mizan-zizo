// تشخيص حي للفشل غير المفسَّر (تراجع الصف المعاد إنشاؤه بعد حذف سابق): يُتخطى افتراضيًّا.
// نفس متغيرات live_sync_test.dart. حسابات معزولة بنطاق محجوز فقط. يطبع حالة الخادم ولا يخفي الفشل.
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

  test('إعادة إنشاء هدف/كيس بنفس المعرّف بعد حذفه سابقًا: جهاز جديد يسحبهما كلاهما', () async {
    HttpOverrides.global = null;
    final pw = File(pwFile!).readAsStringSync().trim();
    final ca = SupabaseClient(url!, key!);
    final ra = await ca.auth.signInWithPassword(email: ea!, password: pw);
    final owner = 'u:${ra.user!.id}';
    final store = SupabaseRemoteStore(ca);
    PortfolioDb open() {
      final d = PortfolioDb.openAt(':memory:', ownerId: owner);
      AlertsDb.sharingConnection(d.connection, ownerId: owner);
      return d;
    }

    SyncEngine eng(PortfolioDb d) => SyncEngine(db: d.connection, ownerId: owner, remote: store);
    Bag bag() => Bag(
          id: 'diag-b1',
          assetCode: 'GOLD_21',
          weightGrams: Decimal.parse('10.5'),
          paidEgpPerGram: Decimal.parse('3000'),
          makingPaidEgp: Decimal.parse('500'),
          boughtAt: DateTime.utc(2026, 10, 1),
          note: 'أول',
        );
    Goal goal() => Goal(id: 'diag-g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'هدف');
    String srv(RemoteSnapshot s) =>
        'rows=${s.rows.map((k, v) => MapEntry(k, v.map((i, r) => MapEntry(i, r.rev))))} tombs=${s.tombstones.map((k, v) => MapEntry(k, v.map((i, r) => MapEntry(i, r))))}';
    final out = StringBuffer();
    try {
      // 1) تشغيل «ملغى» سابق: يُنشأ كيس وهدف ثم يُحذفان ويُرفع الحذف (تبقى شواهد حذف).
      final x = open();
      x.upsert(bag());
      x.upsertGoal(goal());
      await eng(x).sync();
      x.removeGoal('diag-g1');
      x.remove('diag-b1');
      final rx = await eng(x).sync();
      out.writeln('S1 deletes pushed: deletedRemote=${rx.deletedRemote} failures=${rx.failures} server: ${srv(await store.pull())}');
      x.close();

      // 2) تشغيل جديد بنفس المعرّفات.
      final d1 = open();
      d1.upsert(bag());
      d1.upsertGoal(goal());
      final r1 = await eng(d1).sync();
      out.writeln('S2 d1 pushed=${r1.pushed} pulledNew=${r1.pulledNew} failures=${r1.failures} server: ${srv(await store.pull())}');
      final d2 = open();
      final r2 = await eng(d2).sync();
      out.writeln('S3 d2 pulledNew=${r2.pulledNew} pulledUpdated=${r2.pulledUpdated} deletedLocal=${r2.deletedLocal} failures=${r2.failures} d2 bags=${d2.loadAll().length} goals=${d2.loadGoals().length}');
      // ignore: avoid_print
      print('DIAG-RESULT\n$out');
      expect(r2.failures, isEmpty);
      expect(d2.loadAll().length, 1);
      expect(d2.loadGoals().length, 1);
    } finally {
      // ignore: avoid_print
      print('DIAG-LOG\n$out');
    }
  }, skip: enabled ? false : 'اختبار حي', timeout: const Timeout(Duration(minutes: 3)));

  test('بقايا تشغيل ملغى (كيس مطابق المحتوى على الخادم): أول مزامنة لجهاز جديد تربطه ولا ترفعه، فيكون pushed=1 لا 2', () async {
    HttpOverrides.global = null;
    final pw = File(pwFile!).readAsStringSync().trim();
    final ca = SupabaseClient(url!, key!);
    final ra = await ca.auth.signInWithPassword(email: ea!, password: pw);
    final owner = 'u:${ra.user!.id}';
    final store = SupabaseRemoteStore(ca);
    PortfolioDb open() {
      final d = PortfolioDb.openAt(':memory:', ownerId: owner);
      AlertsDb.sharingConnection(d.connection, ownerId: owner);
      return d;
    }

    SyncEngine eng(PortfolioDb d) => SyncEngine(db: d.connection, ownerId: owner, remote: store);
    Bag bag() => Bag(
          id: 'diag2-b1',
          assetCode: 'GOLD_21',
          weightGrams: Decimal.parse('10.5'),
          paidEgpPerGram: Decimal.parse('3000'),
          makingPaidEgp: Decimal.parse('500'),
          boughtAt: DateTime.utc(2026, 10, 1),
          note: 'أول',
        );
    Goal goal() => Goal(id: 'diag2-g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'هدف');
    final out = StringBuffer();
    try {
      // «تشغيل ملغى»: رُفع الكيس وحده (مثل توقف الاختبار قبل نهايته) وبقي على الخادم.
      final aborted = open();
      aborted.upsert(bag());
      final ra0 = await eng(aborted).sync();
      out.writeln('ABORTED run pushed=${ra0.pushed}');
      aborted.close();
      // تشغيل جديد بنفس المعرّف والمحتوى: كيس + هدف.
      final d1 = open();
      d1.upsert(bag());
      d1.upsertGoal(goal());
      final r1 = await eng(d1).sync();
      out.writeln('NEW run d1 pushed=${r1.pushed} pulledNew=${r1.pulledNew} pulledUpdated=${r1.pulledUpdated} failures=${r1.failures} conflicts=${d1.connection.select('SELECT COUNT(*) c FROM sync_conflicts').first['c']}');
      final d2 = open();
      final r2 = await eng(d2).sync();
      out.writeln('d2 pulledNew=${r2.pulledNew} diag2 bags=${d2.loadAll().where((b) => b.id.startsWith('diag2')).length} diag2 goals=${d2.loadGoals().where((g) => g.id.startsWith('diag2')).length}');
      // ignore: avoid_print
      print('DIAG2-RESULT\n$out');
      expect(r1.pushed, 1, reason: 'الكيس رُبط (محتوى مطابق) والهدف وحده رُفع');
      expect(d2.loadAll().where((b) => b.id.startsWith('diag2')).length, 1);
      expect(d2.loadGoals().where((g) => g.id.startsWith('diag2')).length, 1);
      expect(d1.connection.select('SELECT COUNT(*) c FROM sync_conflicts').first['c'], 0);
    } finally {
      // ignore: avoid_print
      print('DIAG2-LOG\n$out');
    }
  }, skip: enabled ? false : 'اختبار حي', timeout: const Timeout(Duration(minutes: 3)));
}
