import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../core/assets/catalog.dart';
import '../../core/clock.dart';
import '../../data/auth_state.dart';
import '../../data/drive_backup.dart';
import '../../data/gold_ohlc.dart';
import '../../data/sync_providers.dart';
import '../../data/pricing_service.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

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
    if (d.inMinutes < 1) return 'أقل من دقيقة';
    if (d.inMinutes < 60) return '${d.inMinutes} دقيقة';
    if (d.inHours < 48) return '${d.inHours} ساعة';
    return '${d.inDays} يوم';
  }

  String _level(StaleLevel l) => switch (l) {
        StaleLevel.fresh => 'حديث',
        StaleLevel.stale => 'قديم نسبيًّا',
        StaleLevel.outdated => 'قديم جدًّا',
      };

  String _src(SourceStamp s) => switch (s) {
        SourceStamp.global => 'عالمي × دولار',
        SourceStamp.local => 'مغذٍّ محلي',
        SourceStamp.demo => 'تجريبي (مش سوق حقيقي)',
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
            Text(on ? 'شغّال' : 'مقفول', style: TextStyle(color: on ? p.up : p.faint, fontSize: MizanType.s14)),
          ]),
        );
    final srcCards = <Widget>[
      Text('حالة المصادر', style: TextStyle(color: p.gold, fontSize: MizanType.s16)),
      ...board.when(
        data: (b) => [
          row('المصدر', _src(b.stamp)),
          row('آخر لقطة', _age(b.capturedAt, now)),
          row('الأصول الحديثة', '${b.quotes.values.where((q) => q.stale == StaleLevel.fresh).length} من ${b.quotes.length}'),
          for (final e in b.quotes.entries)
            if (e.value.stale != StaleLevel.fresh)
              row(kAssets.where((a) => a.code == e.key).map((a) => a.nameAr).firstOrNull ?? e.key,
                  '${_level(e.value.stale)} · ${_age(e.value.capturedAt, now)}',
                  color: p.down),
        ],
        loading: () => [row('الأسعار', 'بيتحمّل...')],
        error: (_, _) => [row('الأسعار', 'آخر جلب فشل', color: p.down)],
      ),
    ];
    final conflicts = ref.watch(conflictsProvider);
    final syncCards = <Widget>[
      row('الدخول', auth.isGuest ? 'ضيف' : 'داخل'),
      row('المزامنة', switch (sync.phase) {
        SyncPhase.running => 'شغالة',
        SyncPhase.failed => 'آخر محاولة فشلت',
        _ => sync.lastOkAt == null ? 'لسه ماتزامنش' : 'آخر نجاح قبل ${_age(sync.lastOkAt!, now)}',
      }),
      row('تعارضات محفوظة للمراجعة', conflicts.when(data: (l) => '${l.length}', loading: () => 'بيتحمّل...', error: (_, _) => 'القراءة فشلت'),
          color: conflicts.hasError ? p.down : null),
    ];
    final backupCards = <Widget>[
      row('نسخ Drive', kDriveBackupEnabled ? 'مفعّل' : 'مقفول في البناء ده'),
    ];
    final children = <Widget>[
      card('الشموع اليومية (عالمي × دولار/أونصة)', Icons.candlestick_chart_outlined, [
        if (!hasSource)
          row('المصدر', 'غير موصّل في البناء ده')
        else
          ...ohlc.when(
            data: (d) => d.isEmpty
                ? [row('الحالة', 'مفيش أيام مسجلة')]
                : [
                    row('عدد الأيام المسجلة', '${d.length}'),
                    row('آخر يوم (UTC)', d.last.day.toIso8601String().substring(0, 10)),
                  ],
            loading: () => [row('الحالة', 'بيتحمّل...')],
            error: (_, _) => [row('الحالة', 'القراءة فشلت', color: p.down)],
          ),
      ]),
      card('حالة المصادر', Icons.show_chart, srcCards.skip(1).toList()),
      card('الحساب والمزامنة', Icons.sync, syncCards),
      card('لوحة المفاتيح (قراءة فقط)', Icons.toggle_on_outlined, [
        flag('نسخ Drive', kDriveBackupEnabled),
        flag('حذف الحساب', ref.watch(accountDeletionEnabledProvider)),
        flag('لوحة المالك', ref.watch(adminAccessProvider)),
        flag('الشموع اليومية', hasSource),
      ]),
      card('النسخ الاحتياطي', Icons.cloud_outlined, backupCards),
      card('تحكم حساس (مقفول)', Icons.lock_outline, [
        Text('تعديل الأسعار العام وصلاحيات المشرفين وأي حذف: مش شغّالة في البناء ده. محتاجة دور مشرف من الخادم وتأكيد صريح منك قبل التفعيل.',
            style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
      ]),
      Text('اللوحة دي بتعرض اللي التطبيق شافه فعلًا على الجهاز. مفيش سجلات سيرفر ولا تعديل أسعار عام هنا.',
          style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة المالك')),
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
