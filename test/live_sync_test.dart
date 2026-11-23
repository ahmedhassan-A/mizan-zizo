// اختبار تكامل حي: عميل Supabase الحقيقي + SyncEngine الحقيقي + SQLite، بجهازين لمستخدم واحد
// ومستخدم ثانٍ. يُتخطى افتراضيًّا. التشغيل (حسابات تجريبية معزولة فقط، بنطاق محجوز):
//   SUPABASE_URL=... SUPABASE_PUBLISHABLE_KEY=... TEST_A_EMAIL=... TEST_B_EMAIL=... \
//   TEST_PASSWORD_FILE=/path flutter test test/live_sync_test.dart
// كلمة السر من ملف لا من الوسائط. بعد التشغيل تُحذف الحسابات وبياناتها من لوحة Supabase.
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/supabase_remote_store.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Bag bag(String id, String grams, {String note = ''}) => Bag(
      id: id,
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse(grams),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.parse('500'),
      boughtAt: DateTime.utc(2026, 10, 1),
      note: note,
    );

void main() {
  final env = Platform.environment;
  final url = env['SUPABASE_URL'];
  final key = env['SUPABASE_PUBLISHABLE_KEY'];
  final ea = env['TEST_A_EMAIL'];
  final eb = env['TEST_B_EMAIL'];
  final pwFile = env['TEST_PASSWORD_FILE'];
  final enabled = url != null && key != null && ea != null && eb != null && pwFile != null;

  test('مزامنة حية: جهازان ومستخدم آخر', () async {
    HttpOverrides.global = null;
    final pw = File(pwFile!).readAsStringSync().trim();
    SupabaseClient mk() => SupabaseClient(url!, key!);
    final ca = mk();
    final cb = mk();
    final ra = await ca.auth.signInWithPassword(email: ea!, password: pw);
    final rb = await cb.auth.signInWithPassword(email: eb!, password: pw);
    final ownerA = 'u:${ra.user!.id}';
    final ownerB = 'u:${rb.user!.id}';
    final storeA = SupabaseRemoteStore(ca);
    final storeB = SupabaseRemoteStore(cb);

    PortfolioDb open(String owner) {
      final d = PortfolioDb.openAt(':memory:', ownerId: owner);
      AlertsDb.sharingConnection(d.connection, ownerId: owner);
      return d;
    }

    SyncEngine eng(PortfolioDb d, String owner, RemoteStore s) => SyncEngine(db: d.connection, ownerId: owner, remote: s);
    int n(PortfolioDb d, String sql) => d.connection.select(sql).first.values.first as int;

    final d1 = open(ownerA);
    final d2 = open(ownerA);
    final d3 = open(ownerB);
    try {
      // 1) جهاز 1 ينشئ كيسًا وهدفًا ويرفع؛ جهاز 2 يسحبهما.
      d1.upsert(bag('live-b1', '10.5', note: 'أول'));
      d1.upsertGoal(Goal(id: 'live-g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'هدف'));
      final r1 = await eng(d1, ownerA, storeA).sync();
      // pushed == 2 يفترض حسابًا بلا بقايا: صف مطابق المحتوى على الخادم (من تشغيل ملغى) يُربط ولا يُرفع.
      if (r1.pushed != 2) {
        // ignore: avoid_print
        print('LIVE-SYNC-PRECONDITION: pushed=${r1.pushed} (leftover identical rows on the server?) server=${(await storeA.pull()).rows.map((k, v) => MapEntry(k, v.keys.toList()))}');
      }
      expect(r1.failures, isEmpty);
      expect(r1.pushed, 2);
      final r2 = await eng(d2, ownerA, storeA).sync();
      if (r2.failures.isNotEmpty || r2.pulledNew != 2) {
        // التقاط حالة عند الفشل (بلا أسرار): معرّفات الصفوف وrev وعدد التعارضات على الجهازين وفي لقطة الخادم،
        // لتمييز فشل الخادم/المحرك من بقايا تشغيل سابق. يُطبع ويُفشل الاختبار كالمعتاد.
        final snap = await storeA.pull();
        String ids(PortfolioDb d) => 'bags=${d.loadAll().map((b) => b.id).toList()} goals=${d.loadGoals().map((g) => g.id).toList()} conflicts=${n(d, 'SELECT COUNT(*) FROM sync_conflicts')} sync_state=${n(d, 'SELECT COUNT(*) FROM sync_state')}';
        // ignore: avoid_print
        print('LIVE-SYNC-FAILURE-CAPTURE r1(pushed=${r1.pushed},pulledNew=${r1.pulledNew}) r2(pushed=${r2.pushed},pulledNew=${r2.pulledNew},pulledUpdated=${r2.pulledUpdated},failures=${r2.failures}) '
            'd1[${ids(d1)}] d2[${ids(d2)}] server{${snap.rows.entries.map((e) => '${e.key}:${e.value.map((k, v) => MapEntry(k, v.rev))}').join(' ')}} complete tombstones=${snap.tombstones.map((k, v) => MapEntry(k, v.length))}');
      }
      expect(r2.failures, isEmpty);
      expect(r2.pulledNew, 2);
      expect(d2.loadAll().single.weightGrams, Decimal.parse('10.5'));
      // مزامنة ثانية بلا تغيير: لا رفع ولا سحب.
      final r1b = await eng(d1, ownerA, storeA).sync();
      expect(r1b.pushed + r1b.pulledNew + r1b.pulledUpdated + r1b.deletedLocal, 0);

      // 2) جهاز 1 يبيع جزءًا (تعديل الكيس + سجل بيع ذرّيًّا)، وجهاز 2 يعدّل الكيس نفسه بلا اتصال.
      d1.upsert(bag('live-b1', '4.5', note: 'أول'));
      d1.connection.execute(
        "INSERT INTO sales (id, owner_id, bag_id, asset_code, sold_grams, gross_egp, fees_egp, cost_basis_egp, realized_profit_egp, sold_at) "
        "VALUES ('live-s1', ?, 'live-b1', 'GOLD_21', '6', '24000', '0', '18000', '6000', '2026-11-22T00:00:00.000Z')",
        [ownerA],
      );
      d2.upsert(bag('live-b1', '10.5', note: 'عدّلته من جهاز 2'));
      final s1 = await eng(d1, ownerA, storeA).sync();
      expect(s1.failures, isEmpty);
      expect(s1.pushed, 2);
      // جهاز 2: تعارض على الكيس؛ الخادم يفوز، ولا بيع عنده فلا عدّ مزدوج.
      final s2 = await eng(d2, ownerA, storeA).sync();
      expect(s2.failures, isEmpty);
      expect(s2.conflicts, 1);
      expect(d2.loadAll().single.weightGrams, Decimal.parse('4.5'));
      expect(n(d2, 'SELECT COUNT(*) FROM sales'), 1);
      expect(n(d2, 'SELECT COUNT(*) FROM sync_conflicts'), 1);

      // 3) حذف على جهاز 1 يصل جهاز 2 كشاهد حذف دائم لا كغياب.
      expect(d1.removeGoal('live-g1'), isTrue);
      expect((await eng(d1, ownerA, storeA).sync()).deletedRemote, 1);
      final s3 = await eng(d2, ownerA, storeA).sync();
      expect(s3.deletedLocal, 1);
      expect(d2.loadGoals(), isEmpty);
      // جهاز ثالث جديد لنفس الحساب لا يبعث الهدف المحذوف.
      final d4 = open(ownerA);
      final s4 = await eng(d4, ownerA, storeA).sync();
      expect(d4.loadGoals(), isEmpty);
      expect(s4.pulledNew, 2); // الكيس والبيع فقط
      d4.close();

      // 4) المستخدم الآخر لا يرى شيئًا من صفوف أ ولا شواهد حذفه، ولا يستطيع تعديلها.
      final snapB = await storeB.pull();
      expect(snapB.rows.values.every((m) => m.isEmpty), isTrue);
      expect(snapB.tombstones.values.every((m) => m.isEmpty), isTrue);
      final snapA = await storeA.pull();
      final aRev = snapA.rows['bags']!['live-b1']!.rev;
      final hit = await storeB.push([PushOp('bags', PushOpKind.update, 'live-b1', baseRev: aRev, row: {'note': 'اختراق'})]);
      expect(hit.ok, isFalse);
      final hitDel = await storeB.push([PushOp('bags', PushOpKind.delete, 'live-b1', baseRev: aRev)]);
      expect(hitDel.ok, isTrue); // لا صف عند ب: لا أثر
      final after = await storeA.pull();
      expect(after.rows['bags']!['live-b1']!.data['note'], isNot('اختراق'));
      expect(after.rows['bags']!.containsKey('live-b1'), isTrue);
      expect(d3.loadAll(), isEmpty);

      // 5) تنظيف: أ يحذف كل شيء عبر المحرك؛ ما تبقى يُحذف مع الحساب من اللوحة.
      d1.remove('live-b1');
      d1.connection.execute("DELETE FROM sales WHERE id = 'live-s1'");
      final c = await eng(d1, ownerA, storeA).sync();
      expect(c.failures, isEmpty);
      final fin = await storeA.pull();
      expect(fin.rows.values.every((m) => m.isEmpty), isTrue);
    } finally {
      d1.close();
      d2.close();
      d3.close();
    }
  }, skip: enabled ? false : 'اختبار حي: يتطلب متغيرات SUPABASE_URL وغيرها', timeout: const Timeout(Duration(minutes: 3)));
}
