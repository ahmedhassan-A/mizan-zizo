import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/clock.dart';
import '../../data/auth_state.dart';
import '../../data/drive_backup.dart';
import '../../data/sync_providers.dart';
import '../../data/pricing_service.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// مسودة لوحة المالك: حالة حقيقية قرأها التطبيق نفسه (أسعار، قِدم، مزامنة، نسخ)،
/// بلا سجلات أو عدادات خادم مخترعة ولا تعديل أسعار عام. مخفية افتراضيًّا:
/// تظهر فقط لو [adminAccessProvider] صحيح، والتفعيل الفعلي مرتبط بدور مشرف من
/// الخادم (لم يُنفَّذ بعد، قرار المالك).
final adminAccessProvider = Provider<bool>((ref) => false);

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
    final children = <Widget>[
      Text('حالة المصادر', style: TextStyle(color: p.gold, fontSize: MizanType.s16)),
      ...board.when(
        data: (b) => [
          row('المصدر', _src(b.stamp)),
          row('آخر لقطة', _age(b.capturedAt, now)),
          for (final e in b.quotes.entries)
            row(kAssets.where((a) => a.code == e.key).map((a) => a.nameAr).firstOrNull ?? e.key, '${_level(e.value.stale)} · ${_age(e.value.capturedAt, now)}',
                color: e.value.stale == StaleLevel.fresh ? null : p.down),
        ],
        loading: () => [row('الأسعار', 'بيتحمّل...')],
        error: (_, _) => [row('الأسعار', 'آخر جلب فشل', color: p.down)],
      ),
      const SizedBox(height: MizanSpacing.x4),
      Text('الحساب والمزامنة', style: TextStyle(color: p.gold, fontSize: MizanType.s16)),
      row('الدخول', auth.isGuest ? 'ضيف' : 'داخل'),
      row('المزامنة', switch (sync.phase) {
        SyncPhase.running => 'شغالة',
        SyncPhase.failed => 'آخر محاولة فشلت',
        _ => sync.lastOkAt == null ? 'لسه ماتزامنش' : 'آخر نجاح قبل ${_age(sync.lastOkAt!, now)}',
      }),
      const SizedBox(height: MizanSpacing.x4),
      Text('النسخ الاحتياطي', style: TextStyle(color: p.gold, fontSize: MizanType.s16)),
      row('نسخ Drive', kDriveBackupEnabled ? 'مفعّل' : 'مقفول في البناء ده'),
      const SizedBox(height: MizanSpacing.x4),
      Text('اللوحة دي بتعرض اللي التطبيق شافه فعلًا على الجهاز. مفيش سجلات سيرفر ولا تعديل أسعار عام هنا.',
          style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('لوحة المالك')),
      body: ListView(padding: const EdgeInsets.all(MizanSpacing.x4), children: children),
    );
  }
}
