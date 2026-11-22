import 'dart:math';

import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/sync_engine.dart';

import 'support/fake_remote.dart';

/// تسلسلات عشوائية بذرة ثابتة لجهازين على خادم وهمي بأعطال (انقطاع، ضياع رد، لقطة تُخفي صفًّا،
/// تعديل/حذف من جهاز آخر). بعد إزالة الأعطال والمزامنة حتى الاستقرار يجب أن يتطابق كل شيء.
/// الفشل يطبع البذرة والخطوات لإعادة التشغيل نفسها.
void main() {
  const owner = 'u:alice';
  const ids = ['g1', 'g2', 'g3', 'g4'];

  for (var seed = 1; seed <= 60; seed++) {
    test('تقارب جهازين بعد تسلسل عشوائي (seed $seed)', () async {
      final rnd = Random(seed);
      final remote = FakeRemote();
      PortfolioDb open() {
        final d = PortfolioDb.openAt(':memory:', ownerId: owner);
        AlertsDb.sharingConnection(d.connection, ownerId: owner);
        return d;
      }

      final devs = [open(), open()];
      final log = <String>[];
      final written = <String, Set<String>>{for (final i in ids) i: {}};
      var counter = 0;
      SyncEngine eng(int i) => SyncEngine(db: devs[i].connection, ownerId: owner, remote: remote);
      Goal goal(String id, String name) =>
          Goal(id: id, metal: 'GOLD', targetGrams: Decimal.parse('${10 + counter}'), name: name);

      try {
        for (var step = 0; step < 50; step++) {
          final d = rnd.nextInt(2);
          final id = ids[rnd.nextInt(ids.length)];
          switch (rnd.nextInt(9)) {
            case 0 || 1 || 2:
              final name = 'n${++counter}';
              written[id]!.add(name);
              devs[d].upsertGoal(goal(id, name));
              log.add('d$d upsert $id=$name');
            case 3:
              final ok = devs[d].removeGoal(id);
              log.add('d$d remove $id ($ok)');
            case 4:
              if (remote.data['goals']!.containsKey(id)) {
                final name = 'srv${++counter}';
                written[id]!.add(name);
                remote.serverEdit('goals', id, {'name': name});
                log.add('server edit $id=$name');
              }
            case 5:
              if (remote.data['goals']!.containsKey(id)) {
                remote.serverDelete('goals', id);
                log.add('server delete $id');
              }
            case 6:
              remote.failPush = !remote.failPush;
              log.add('failPush=${remote.failPush}');
            case 7:
              remote.hideIds = rnd.nextBool() ? {id} : {};
              log.add('hide=${remote.hideIds}');
            default:
              remote.dropResponseAfterCommit = rnd.nextInt(4) == 0;
              final hidden = remote.hideIds;
              final before = devs[d].loadGoals().map((g) => g.id).toSet();
              final r = await eng(d).sync();
              final after = devs[d].loadGoals().map((g) => g.id).toSet();
              // الغياب ليس حذفًا: صف محلي أخفته لقطة الخادم لا يختفي محليًّا.
              for (final h in hidden) {
                if (before.contains(h) && !remote.tombs['goals']!.containsKey(h)) {
                  expect(after.contains(h), isTrue, reason: 'الغياب عُدّ حذفًا لـ $h\nseed $seed\n${log.join('\n')}');
                }
              }
              log.add('d$d sync(drop=${remote.dropResponseAfterCommit}) ok=${r.ok} push=${r.pushed} new=${r.pulledNew} upd=${r.pulledUpdated}');
          }
        }
        remote
          ..failPush = false
          ..failPull = false
          ..dropResponseAfterCommit = false
          ..hideIds = {}
          ..snapshotIncomplete = false;
        for (var i = 0; i < 4; i++) {
          await eng(i % 2).sync();
        }
        final settle = [await eng(0).sync(), await eng(1).sync()];
        final why = 'seed $seed\n${log.join('\n')}';
        for (final r in settle) {
          expect(r.ok, isTrue, reason: why);
          expect(r.pushed + r.pulledNew + r.pulledUpdated + r.deletedLocal + r.deletedRemote, 0, reason: 'غير مستقر: $why');
        }
        final server = remote.data['goals']!;
        for (final d in devs) {
          final local = {for (final g in d.loadGoals()) g.id: g.name};
          expect(local.keys.toSet(), server.keys.toSet(), reason: 'ids: $why');
          for (final e in local.entries) {
            expect(server[e.key]!['name'], e.value, reason: 'name ${e.key}: $why');
            expect(written[e.key]!.contains(e.value), isTrue, reason: 'قيمة لم تُكتب قط ${e.key}: $why');
          }
        }
      } finally {
        for (final d in devs) {
          d.close();
        }
      }
    });
  }
}
