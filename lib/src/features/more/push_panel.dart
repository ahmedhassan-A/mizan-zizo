import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_state.dart';
import '../../data/push_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// إشعارات التنبيهات: شرح داخل التطبيق قبل أي طلب إذن من النظام. لا ادعاء "مفعّلة" بلا مرسل حقيقي.
class PushPanel extends ConsumerWidget {
  const PushPanel({super.key});

  Future<void> _start(BuildContext context, WidgetRef ref) async {
    final live = ref.read(pushSenderLiveProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إشعارات التنبيهات'),
        content: Text(live
            ? 'هنطلب منك إذن إشعارات من النظام. بعدها الجهاز ده بيتسجّل عندنا باسم حسابك بس، عشان لما تنبيه سعر يتحقق توصلك رسالة حتى لو التطبيق مقفول. تقدر ترفض ومفيش حاجة هتتأثر، والتنبيهات هتفضل بتظهر جوه التطبيق.'
            : 'هنطلب منك إذن إشعارات من النظام، وبعدها الجهاز ده بيتسجّل عندنا باسم حسابك بس. إرسال الإشعارات نفسه لسه مش شغّال، فمش هتوصلك رسائل دلوقتي، والتنبيهات بتظهر جوه التطبيق. التسجيل بيجهّز الجهاز لحد ما الإرسال يشتغل. تقدر ترفض ومفيش حاجة هتتأثر.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('مش دلوقتي')),
          TextButton(key: const Key('push-confirm'), onPressed: () => Navigator.pop(ctx, true), child: const Text('كمّل')),
        ],
      ),
    );
    if (ok == true) await ref.read(pushControllerProvider.notifier).enable();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(pushGatewayProvider) == null) return const SizedBox.shrink();
    final p = context.palette;
    final guest = ref.watch(authProvider).isGuest;
    final phase = ref.watch(pushControllerProvider).phase;
    final live = ref.watch(pushSenderLiveProvider);
    final status = switch (phase) {
      PushPhase.working => 'بنجهّز...',
      PushPhase.registered => live ? 'الجهاز مسجّل وهتوصلك التنبيهات.' : 'الجهاز اتسجّل، بس إرسال الإشعارات لسه مش شغّال. التنبيهات بتظهر جوه التطبيق.',
      PushPhase.denied => 'رفضت الإذن. تقدر تفعّله من إعدادات الجهاز.',
      PushPhase.unavailable => 'الإشعارات مش متاحة في النسخة دي.',
      PushPhase.failed => 'ماتمّش التسجيل. جرّب تاني.',
      PushPhase.idle => 'التنبيهات بتظهر جوه التطبيق بس لحد ما تفعّل الإشعارات.',
    };
    final enabled = !guest && phase != PushPhase.working && phase != PushPhase.registered;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ListTile(
        key: const Key('push-enable'),
        leading: Icon(Icons.notifications_active_outlined, color: p.gold, size: 20),
        title: Text('فعّل إشعارات التنبيهات', style: TextStyle(color: enabled ? p.text : p.faint)),
        subtitle: Text(guest ? 'سجّل دخولك الأول.' : status,
            style: TextStyle(color: phase == PushPhase.failed ? p.down : p.faint, fontSize: MizanType.s12)),
        onTap: enabled ? () => _start(context, ref) : null,
      ),
    ]);
  }
}
