import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui_lang.dart';
import 'alerts_db.dart';
import 'alerts_providers.dart';
import 'auth_state.dart';
import 'portfolio_providers.dart';
import 'sync_engine.dart';
import 'supabase_remote_store.dart';

/// المخزن البعيد؛ null لو الحسابات غير مهيأة (بناء بلا dart-define). يُربط في main.
final remoteStoreProvider = Provider<RemoteStore?>((ref) => null);

enum SyncPhase { idle, running, done, failed }

class SyncStatus {
  const SyncStatus({this.phase = SyncPhase.idle, this.lastOkAt, this.message, this.held = const []});
  final SyncPhase phase;
  final DateTime? lastOkAt;

  /// رسالة عربية صادقة بما حدث (أرقام فعلية أو سبب الفشل).
  final String? message;

  /// عناصر معلّقة لم تُرفع لتجاوزها حدود الحجم (أسماء مقروءة)؛ تبقى على الجهاز.
  final List<String> held;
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
      final bound = remote is SupabaseRemoteStore ? remote.boundTo(owner) : remote;
      final rep = await SyncEngine(db: db.connection, ownerId: owner, remote: bound).sync();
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
          message: syncDoneMessage(rep),
        );
      } else {
        state = SyncStatus(
          phase: SyncPhase.failed,
          lastOkAt: state.lastOkAt,
          held: List.of(rep.quarantined),
          message: syncFailureMessage(rep),
        );
      }
    } catch (_) {
      state = SyncStatus(
        phase: SyncPhase.failed,
        lastOkAt: state.lastOkAt,
        message: tr('المزامنة ماكملتش. بياناتك المحلية سليمة.', 'Sync did not finish. Your local data is safe.'),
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

/// رسالة صادقة بما رُفع وما لم يُرفع. العناصر المعزولة (rep.quarantined، بنية منفصلة) دائمة لا تُعاد بالمحاولة؛
/// بقية rep.failures تُعاد. لا نصائح حذف ولا وعد بحل تلقائي.
String syncFailureMessage(SyncReport rep) {
  final other = rep.failures;
  final b = StringBuffer();
  if (rep.quarantined.isNotEmpty) {
    final n = rep.quarantined.length;
    final names = rep.quarantined.join(tr('، ', ', '));
    b.write(tr(
      'المزامنة اترفع منها ${rep.pushed} بس: $n عنصر ما اترفعش لأن حجمه أكبر من حد المزامنة، وهو: $names. '  // l10n-ok: inside a multi-line tr-call (starts on the line above); English twin is the next argument
          'ده مش هيتحل بإعادة المحاولة، والعنصر باقي على جهازك سليم ومش متزامن مع حسابك.',  // l10n-ok: continuation of the same multi-line tr-call
      'Sync uploaded only ${rep.pushed}: $n item(s) were not uploaded because they are over the sync size limit: $names. '
          'Retrying will not fix this. The item stays intact on your device and is not synced to your account.',
    ));
  }
  if (other.isNotEmpty) {
    if (b.isNotEmpty) b.write(' ');
    b.write(other.length == 1 && other.first.length <= 220
        ? other.first
        : tr('في ${other.length} مشكلة تانية في المزامنة، بياناتك المحلية سليمة وهنعيد المحاولة.',
            '${other.length} other sync problem(s). Your local data is intact and we will retry.'));
  }
  return b.toString();
}

/// رسالة نجاح المزامنة بالعربي أو الإنجليزي (الأعداد فقط، بلا نص خام).
String syncDoneMessage(SyncReport rep) {
  final pulled = rep.pulledNew + rep.pulledUpdated;
  final deleted = rep.deletedLocal + rep.deletedRemote;
  final ar = StringBuffer('اتزامن: ${rep.pushed} اترفع، $pulled اتسحب');  // l10n-ok: Arabic buffer paired with en buffer; both passed to tr at return
  final en = StringBuffer('Synced: ${rep.pushed} uploaded, $pulled downloaded');
  if (deleted > 0) {
    ar.write('، $deleted حذف');  // l10n-ok: Arabic buffer paired with en buffer; both passed to tr at return
    en.write(', $deleted deleted');
  }
  if (rep.conflicts > 0) {
    ar.write('، ${rep.conflicts} تعارض اتحسم لصالح نسخة السيرفر ونسختك محفوظة للمراجعة');  // l10n-ok: Arabic buffer paired with en buffer; both passed to tr at return
    en.write(', ${rep.conflicts} conflict(s) resolved in favour of the server version; yours is saved for review');
  }
  return tr(ar.toString(), en.toString());
}
