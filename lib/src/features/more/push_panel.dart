import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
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
        title: Text(tr('إشعارات التنبيهات', 'Alert notifications')),
        content: Text(live
            ? tr('هنطلب منك إذن إشعارات من النظام. بعدها الجهاز ده بيتسجّل عندنا باسم حسابك بس، عشان لما تنبيه سعر يتحقق توصلك رسالة حتى لو التطبيق مقفول. تقدر ترفض ومفيش حاجة هتتأثر، والتنبيهات هتفضل بتظهر جوه التطبيق.', 'We will ask for notification permission from the system. After that this device is registered with us under your account only, so that when a price alert triggers you get a message even if the app is closed. You can refuse and nothing is affected; alerts will keep appearing inside the app.')
            : tr('هنطلب منك إذن إشعارات من النظام، وبعدها الجهاز ده بيتسجّل عندنا باسم حسابك بس. إرسال الإشعارات نفسه لسه مش شغّال، فمش هتوصلك رسائل دلوقتي، والتنبيهات بتظهر جوه التطبيق. التسجيل بيجهّز الجهاز لحد ما الإرسال يشتغل. تقدر ترفض ومفيش حاجة هتتأثر.', 'We will ask for notification permission from the system, then this device is registered with us under your account only. Sending notifications itself is not running yet, so you will not get messages now; alerts appear inside the app. Registration prepares the device until sending works. You can refuse and nothing is affected.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('مش دلوقتي', 'Not now'))),
          TextButton(key: Key('push-confirm'), onPressed: () => Navigator.pop(ctx, true), child: Text(tr('كمّل', 'Continue'))),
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
      PushPhase.working => tr('بنجهّز...', 'Preparing...'),
      PushPhase.registered => live ? tr('الجهاز مسجّل وهتوصلك التنبيهات.', 'The device is registered and you will receive alerts.') : tr('الجهاز اتسجّل، بس إرسال الإشعارات لسه مش شغّال. التنبيهات بتظهر جوه التطبيق.', 'The device is registered, but sending notifications is not running yet. Alerts appear inside the app.'),
      PushPhase.denied => tr('رفضت الإذن. تقدر تفعّله من إعدادات الجهاز.', 'You declined the permission. You can enable it in device settings.'),
      PushPhase.unavailable => tr('الإشعارات مش متاحة في النسخة دي.', 'Notifications are not available in this version.'),
      PushPhase.failed => tr('ماتمّش التسجيل. جرّب تاني.', 'Registration didn\'t complete. Try again.'),
      PushPhase.idle => tr('التنبيهات بتظهر جوه التطبيق بس لحد ما تفعّل الإشعارات.', 'Alerts appear inside the app only until you enable notifications.'),
    };
    final enabled = !guest && phase != PushPhase.working && phase != PushPhase.registered;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ListTile(
        key: const Key('push-enable'),
        leading: Icon(Icons.notifications_active_outlined, color: p.gold, size: 20),
        title: Text(tr('فعّل إشعارات التنبيهات', 'Enable alert notifications'), style: TextStyle(color: enabled ? p.text : p.faint)),
        subtitle: Text(guest ? tr('سجّل دخولك الأول.', 'Sign in first.') : status,
            style: TextStyle(color: phase == PushPhase.failed ? p.down : p.faint, fontSize: MizanType.s12)),
        onTap: enabled ? () => _start(context, ref) : null,
      ),
    ]);
  }
}
