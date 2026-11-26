import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../core/assets/catalog.dart';
import '../../core/clock.dart';
import '../../data/auth_state.dart';
import '../../data/drive_backup.dart';
import '../../data/gold_ohlc.dart';
import '../../data/sync_providers.dart';
import '../../data/alerts_providers.dart';
import '../../data/portfolio_providers.dart';
import '../../data/push_service.dart';
import '../../data/pricing_service.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../home/ingot_illustration.dart';

/// مسودة لوحة المالك: حالة حقيقية قرأها التطبيق نفسه (أسعار، قِدم، مزامنة، نسخ)،
/// بلا سجلات أو عدادات خادم مخترعة ولا تعديل أسعار عام. مخفية افتراضيًّا:
/// تظهر فقط لو [adminAccessProvider] صحيح، والتفعيل الفعلي مرتبط بدور مشرف من
/// الخادم (لم يُنفَّذ بعد، قرار المالك).
/// السلطة الوحيدة لدور المشرف هي الخادم (دالة is_admin() في الهجرة 0009). التطبيق يسأل فقط؛
/// لا علم محلي ولا قيمة تُحفظ على الجهاز. null = غير موصّل في البناء.
abstract class AdminRoleChecker {
  Future<bool> isAdmin();
}

final adminRoleCheckerProvider = Provider<AdminRoleChecker?>((ref) => null);

/// يُسأل الخادم عند كل تغيّر في هوية المستخدم. أي خطأ أو غياب الدالة أو ضيف = false (فشل مغلق).
final adminRoleProvider = FutureProvider<bool>((ref) async {
  final c = ref.watch(adminRoleCheckerProvider);
  final signedIn = !ref.watch(authProvider).isGuest;
  if (c == null || !signedIn) return false;
  try {
    return await c.isAdmin() == true;
  } catch (_) {
    return false;
  }
});

final adminAccessProvider = Provider<bool>((ref) => ref.watch(adminRoleProvider).value ?? false);

class AdminStatusScreen extends ConsumerWidget {
  const AdminStatusScreen({super.key});

  String _age(DateTime at, DateTime now) {
    final d = now.difference(at);
    if (d.inMinutes < 1) return tr('أقل من دقيقة', 'Less than a minute');
    if (d.inMinutes < 60) return tr('${d.inMinutes} دقيقة', '${d.inMinutes} min');
    if (d.inHours < 48) return tr('${d.inHours} ساعة', '${d.inHours} h');
    return tr('${d.inDays} يوم', '${d.inDays} d');
  }

  String _level(StaleLevel l) => switch (l) {
        StaleLevel.fresh => tr('حديث', 'Fresh'),
        StaleLevel.stale => tr('قديم نسبيًّا', 'Somewhat old'),
        StaleLevel.outdated => tr('قديم جدًّا', 'Very old'),
      };

  String _src(SourceStamp s) => switch (s) {
        SourceStamp.global => tr('عالمي × دولار', 'Global x dollar'),
        SourceStamp.local => tr('مغذٍّ محلي', 'Local feed'),
        SourceStamp.demo => tr('تجريبي (مش سوق حقيقي)', 'Demo (not a real market)'),
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final board = ref.watch(freshBoardProvider);
    final sync = ref.watch(syncProvider);
    final auth = ref.watch(authProvider);
    final now = mizanNow();
    Widget row(String k, String v, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(k, style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
            Text(v, style: TextStyle(color: color ?? p.text, fontSize: MizanType.s14)),
          ]),
        );
    final ohlc = ref.watch(goldOhlcProvider);
    final hasSource = ref.watch(goldOhlcSourceProvider) != null;
    Widget card(String title, IconData icon, List<Widget> kids) => Container(
          margin: const EdgeInsets.only(bottom: MizanSpacing.x3),
          padding: const EdgeInsets.all(MizanSpacing.x4),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(MizanRadii.md),
            border: Border.all(color: p.hairline),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, color: p.gold, size: 18),
              const SizedBox(width: MizanSpacing.x2),
              Expanded(child: Text(title, style: TextStyle(color: p.gold, fontSize: MizanType.s16))),
            ]),
            const SizedBox(height: MizanSpacing.x2),
            ...kids,
          ]),
        );
    Widget flag(String name, bool on) => Padding(
          padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
          child: Row(children: [
            Expanded(child: Text(name, style: TextStyle(color: p.text, fontSize: MizanType.s14))),
            Text(on ? tr('شغّال', 'On') : tr('مقفول', 'Off'), style: TextStyle(color: on ? p.up : p.faint, fontSize: MizanType.s14)),
          ]),
        );
    final srcCards = <Widget>[
      Text(tr('حالة المصادر', 'Source status'), style: TextStyle(color: p.gold, fontSize: MizanType.s16)),
      ...board.when(
        data: (b) => [
          row(tr('المصدر', 'Source'), _src(b.stamp)),
          row(tr('آخر لقطة', 'Last snapshot'), _age(b.capturedAt, now)),
          row(tr('الأصول الحديثة', 'Fresh assets'), tr('${b.quotes.values.where((q) => q.stale == StaleLevel.fresh).length} من ${b.quotes.length}', '${b.quotes.values.where((q) => q.stale == StaleLevel.fresh).length} of ${b.quotes.length}')),
          for (final e in b.quotes.entries)
            if (e.value.stale != StaleLevel.fresh)
              row(kAssets.where((a) => a.code == e.key).map((a) => a.label).firstOrNull ?? e.key,
                  '${_level(e.value.stale)} · ${_age(e.value.capturedAt, now)}',
                  color: p.down),
        ],
        loading: () => [row(tr('الأسعار', 'Prices'), tr('بيتحمّل...', 'Loading...'))],
        error: (_, _) => [row(tr('الأسعار', 'Prices'), tr('آخر جلب فشل', 'Last fetch failed'), color: p.down)],
      ),
    ];
    String countOf(AsyncValue<List<Object?>> v) => v.when(
        data: (l) => '${l.length}',
        loading: () => tr('بيتحمّل...', 'Loading...'),
        error: (_, _) => tr('القراءة فشلت', 'Read failed'));
    final conflicts = ref.watch(conflictsProvider);
    final syncCards = <Widget>[
      row(tr('الدخول', 'Sign-in'), auth.isGuest ? tr('ضيف', 'Guest') : tr('داخل', 'Signed in')),
      row(tr('المزامنة', 'Sync'), switch (sync.phase) {
        SyncPhase.running => tr('شغالة', 'Running'),
        SyncPhase.failed => tr('آخر محاولة فشلت', 'Last attempt failed'),
        _ => sync.lastOkAt == null ? tr('لسه ماتزامنش', 'Not synced yet') : tr('آخر نجاح قبل ${_age(sync.lastOkAt!, now)}', 'Last success ${_age(sync.lastOkAt!, now)} ago'),
      }),
      row(tr('تعارضات محفوظة للمراجعة', 'Conflicts saved for review'), conflicts.when(data: (l) => '${l.length}', loading: () => tr('بيتحمّل...', 'Loading...'), error: (_, _) => tr('القراءة فشلت', 'Read failed')),
          color: conflicts.hasError ? p.down : null),
    ];
    final backupCards = <Widget>[
      row(tr('نسخ Drive', 'Drive backups'), kDriveBackupEnabled ? tr('مفعّل', 'Enabled') : tr('مقفول في البناء ده', 'Off in this build')),
    ];
    final children = <Widget>[
      card(tr('الشموع اليومية (عالمي × دولار/أونصة)', 'Daily candles (global x dollar/ounce)'), Icons.candlestick_chart_outlined, [
        if (!hasSource)
          row(tr('المصدر', 'Source'), tr('غير موصّل في البناء ده', 'Not connected in this build'))
        else
          ...ohlc.when(
            data: (d) => d.isEmpty
                ? [row(tr('الحالة', 'Status'), tr('مفيش أيام مسجلة', 'No recorded days'))]
                : [
                    row(tr('عدد الأيام المسجلة', 'Recorded days'), '${d.length}'),
                    row(tr('آخر يوم (UTC)', 'Last day (UTC)'), d.last.day.toIso8601String().substring(0, 10)),
                  ],
            loading: () => [row(tr('الحالة', 'Status'), tr('بيتحمّل...', 'Loading...'))],
            error: (_, _) => [row(tr('الحالة', 'Status'), tr('القراءة فشلت', 'Read failed'), color: p.down)],
          ),
      ]),
      card(tr('حالة المصادر', 'Source status'), Icons.show_chart, srcCards.skip(1).toList()),
      card(tr('الحساب والمزامنة', 'Account and sync'), Icons.sync, syncCards),
      card(tr('لوحة المفاتيح (قراءة فقط)', 'Switches (read only)'), Icons.toggle_on_outlined, [
        flag(tr('نسخ Drive', 'Drive backups'), kDriveBackupEnabled),
        flag(tr('حذف الحساب', 'Account deletion'), ref.watch(accountDeletionEnabledProvider)),
        flag(tr('لوحة المالك', 'Owner panel'), ref.watch(adminAccessProvider)),
        flag(tr('الشموع اليومية', 'Daily candles'), hasSource),
        flag(tr('إرسال الإشعارات', 'Push sending'), ref.watch(pushSenderLiveProvider)),
      ]),
      card(tr('البيانات على الجهاز', 'Data on this device'), Icons.storage_outlined, [
        row(tr('الشنط', 'Bags'), countOf(ref.watch(bagsProvider))),
        row(tr('المبيعات', 'Sales'), countOf(ref.watch(salesProvider))),
        row(tr('الأهداف', 'Goals'), countOf(ref.watch(goalsProvider))),
        row(tr('تنبيهات اتفعّلت', 'Fired alerts'), countOf(ref.watch(alertEventsProvider))),
        row(tr('تنبيهات غير مقروءة', 'Unread alerts'), ref.watch(alertEventsProvider).when(
            data: (l) => '${l.where((e) => !e.read).length}',
            loading: () => tr('بيتحمّل...', 'Loading...'),
            error: (_, _) => tr('القراءة فشلت', 'Read failed'))),
      ]),
      card(tr('النسخ الاحتياطي', 'Backup'), Icons.cloud_outlined, backupCards),
      card(tr('تحكم حساس (مقفول)', 'Sensitive controls (locked)'), Icons.lock_outline, [
        Text(tr('تعديل الأسعار العام وصلاحيات المشرفين وأي حذف: مش شغّالة في البناء ده. محتاجة دور مشرف من الخادم وتأكيد صريح منك قبل التفعيل.', 'Global price edits, admin permissions and any deletion are not active in this build. They need an admin role from the server and your explicit confirmation before activation.'),
            style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
      ]),
      Text(tr('اللوحة دي بتعرض اللي التطبيق شافه فعلًا على الجهاز. مفيش سجلات سيرفر ولا تعديل أسعار عام هنا.', 'This panel shows what the app actually saw on the device. There are no server logs and no global price editing here.'),
          style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('لوحة المالك', 'Owner panel')),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: MizanSpacing.x4),
            child: ExcludeSemantics(child: Mizan3dIcon(name: 'gear', size: 30, fallback: const SizedBox(width: 30, height: 30))),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(MizanSpacing.x4), children: children),
    );
  }
}

/// تنفيذ Supabase: استدعاء rpc('is_admin'). الخادم يحسم من auth.uid() فقط، ولا يقبل معرّفًا من العميل.
class SupabaseAdminRoleChecker implements AdminRoleChecker {
  SupabaseAdminRoleChecker(this._client);
  final SupabaseClient _client;
  @override
  Future<bool> isAdmin() async => (await _client.rpc('is_admin')) == true;
}
