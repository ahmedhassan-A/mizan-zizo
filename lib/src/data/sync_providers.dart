import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'alerts_db.dart';
import 'alerts_providers.dart';
import 'auth_state.dart';
import 'portfolio_providers.dart';
import 'sync_engine.dart';

/// المخزن البعيد؛ null لو الحسابات غير مهيأة (بناء بلا dart-define). يُربط في main.
final remoteStoreProvider = Provider<RemoteStore?>((ref) => null);

enum SyncPhase { idle, running, done, failed }

class SyncStatus {
  const SyncStatus({this.phase = SyncPhase.idle, this.lastOkAt, this.message});
  final SyncPhase phase;
  final DateTime? lastOkAt;

  /// رسالة عربية صادقة بما حدث (أرقام فعلية أو سبب الفشل).
  final String? message;
}

/// يشغّل المزامنة لمالك مسجَّل فقط. لا شيء يُرسل للضيف أبدًا.
/// يُستدعى عند الدخول وعند الضغط اليدوي؛ لا مزامنة خلفية مجدولة بعد (فجوة معلنة).
class SyncController extends Notifier<SyncStatus> {
  bool _running = false;

  @override
  SyncStatus build() => const SyncStatus();

  Future<void> syncNow() async {
    final owner = ref.read(currentOwnerProvider);
    final remote = ref.read(remoteStoreProvider);
    if (!owner.startsWith('u:') || remote == null) return;
    if (_running) return;
    _running = true;
    state = SyncStatus(phase: SyncPhase.running, lastOkAt: state.lastOkAt);
    try {
      final db = await ref.read(portfolioDbProvider.future);
      if (db.ownerId != owner) return; // تبدّل الحساب أثناء الانتظار: لا نزامن لمالك آخر
      // جدول التنبيهات يُنشأ عند أول فتح لقاعدته؛ نضمن وجوده قبل المزامنة (idempotent).
      AlertsDb.sharingConnection(db.connection, ownerId: owner);
      final rep = await SyncEngine(db: db.connection, ownerId: owner, remote: remote).sync();
      // ما تغيّر محليًّا بالسحب أو الحذف يظهر فورًا.
      ref
        ..invalidate(bagsProvider)
        ..invalidate(goalsProvider)
        ..invalidate(salesProvider)
        ..invalidate(zakatRecordsProvider)
        ..invalidate(alertRulesProvider)
        ..invalidate(conflictsProvider);
      if (ref.read(currentOwnerProvider) != owner) return;
      if (rep.ok) {
        state = SyncStatus(
          phase: SyncPhase.done,
          lastOkAt: DateTime.now(),
          message: 'اتزامن: ${rep.pushed} اترفع، ${rep.pulledNew + rep.pulledUpdated} اتسحب'
              '${rep.deletedLocal + rep.deletedRemote > 0 ? '، ${rep.deletedLocal + rep.deletedRemote} حذف' : ''}'
              '${rep.conflicts > 0 ? '، ${rep.conflicts} تعارض اتحسم لصالح نسخة السيرفر ونسختك محفوظة للمراجعة' : ''}',
        );
      } else {
        state = SyncStatus(
          phase: SyncPhase.failed,
          lastOkAt: state.lastOkAt,
          message: 'المزامنة ماكملتش (${rep.failures.length} مشكلة). بياناتك المحلية سليمة وهنعيد المحاولة.',
        );
      }
    } catch (_) {
      state = SyncStatus(
        phase: SyncPhase.failed,
        lastOkAt: state.lastOkAt,
        message: 'المزامنة ماكملتش. بياناتك المحلية سليمة.',
      );
    } finally {
      _running = false;
    }
  }
}

/// التعارضات المحفوظة للحساب الحالي (فارغة للضيف).
final conflictsProvider = FutureProvider<List<SavedConflict>>((ref) async {
  final owner = ref.watch(currentOwnerProvider);
  if (!owner.startsWith('u:')) return const [];
  final db = await ref.watch(portfolioDbProvider.future);
  if (db.ownerId != owner) return const [];
  return SyncEngine.listConflicts(db.connection, owner);
});

final syncProvider = NotifierProvider<SyncController, SyncStatus>(SyncController.new);

/// عدد المبيعات المتراجَع عنها بسبب تعارض مزامنة ولم تُحسم محاسبيًّا بعد.
/// «تمت المراجعة» وحدها لا تُنقص هذا العدد؛ فقط إعادة التسجيل أو الإقرار الصريح بالتكرار.
final unresolvedSaleConflictsProvider = Provider<int>((ref) {
  final list = ref.watch(conflictsProvider).value ?? const <SavedConflict>[];
  return list.where((c) => c.isUnresolvedSale).length;
});
