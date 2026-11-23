// تشخيص حي: دلالة حذف مستخدم ب لمعرّف يخص أ عبر sync_push، وحذف ب لصفه هو بنسخة قديمة. يُتخطى افتراضيًّا.
// متغيرات: SUPABASE_URL، SUPABASE_PUBLISHABLE_KEY، TEST_A_EMAIL، TEST_B_EMAIL، TEST_PASSWORD_FILE. حسابات معزولة بنطاق محجوز.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/supabase_remote_store.dart';
import 'package:mizan/src/data/sync_engine.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final env = Platform.environment;
  final url = env['SUPABASE_URL'];
  final key = env['SUPABASE_PUBLISHABLE_KEY'];
  final ea = env['TEST_A_EMAIL'];
  final eb = env['TEST_B_EMAIL'];
  final pwFile = env['TEST_PASSWORD_FILE'];
  final enabled = url != null && key != null && ea != null && eb != null && pwFile != null;

  test('حذف ب لمعرّف أ، ثم حذف ب لصفه بنسخة قديمة', () async {
    HttpOverrides.global = null;
    final pw = File(pwFile!).readAsStringSync().trim();
    final ca = SupabaseClient(url!, key!), cb = SupabaseClient(url, key);
    await ca.auth.signInWithPassword(email: ea!, password: pw);
    await cb.auth.signInWithPassword(email: eb!, password: pw);
    final a = SupabaseRemoteStore(ca), b = SupabaseRemoteStore(cb);
    final bagRow = {
      'asset_code': 'GOLD_21',
      'weight_grams': '1',
      'paid_egp_per_gram': '3000',
      'making_paid_egp': '0',
      'bought_at': '2026-10-01T00:00:00.000Z',
      'note': '',
    };
    final out = StringBuffer();
    try {
      final ins = await a.push([PushOp('bags', PushOpKind.insert, 'diag3-b1', row: bagRow)]);
      out.writeln('A insert ok=${ins.ok} revs=${ins.revs}');
      final aRev = ins.revs['bags/diag3-b1']!;
      final cross = await b.push([PushOp('bags', PushOpKind.delete, 'diag3-b1', baseRev: aRev)]);
      out.writeln('B delete of A id (A rev) ok=${cross.ok} conflicts=${cross.conflicts}');
      final aAfter = await a.pull();
      out.writeln('A row still there=${aAfter.rows['bags']!.containsKey('diag3-b1')}');
      final own = await b.push([PushOp('bags', PushOpKind.insert, 'diag3-b2', row: bagRow)]);
      out.writeln('B insert own ok=${own.ok} revs=${own.revs}');
      final stale = await b.push([PushOp('bags', PushOpKind.delete, 'diag3-b2', baseRev: own.revs['bags/diag3-b2']! - 1)]);
      out.writeln('B delete own with stale rev ok=${stale.ok} conflicts=${stale.conflicts}');
      final good = await b.push([PushOp('bags', PushOpKind.delete, 'diag3-b2', baseRev: own.revs['bags/diag3-b2']!)]);
      out.writeln('B delete own with right rev ok=${good.ok}');
      // ignore: avoid_print
      print('DELSEM-RESULT\n$out');
      expect(cross.ok, isTrue);
      expect(aAfter.rows['bags']!.containsKey('diag3-b1'), isTrue);
      expect(stale.ok, isFalse);
      expect(good.ok, isTrue);
      await a.push([PushOp('bags', PushOpKind.delete, 'diag3-b1', baseRev: aRev)]);
    } finally {
      // ignore: avoid_print
      print('DELSEM-LOG\n$out');
    }
  }, skip: enabled ? false : 'اختبار حي', timeout: const Timeout(Duration(minutes: 2)));
}
