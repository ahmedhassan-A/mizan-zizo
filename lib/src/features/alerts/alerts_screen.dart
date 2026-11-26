import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'alerts_home.dart';
import '../widgets/mizan_widgets.dart';

/// التنبيهات (7.5): خلف حساب بقرار المالك المحسوم (23 نوفمبر: «التنبيهات محتاجة
/// تسجيل دخول زي المحفظة»)؛ التذكير بسببه المحدد وقابل للتخطي (19.1).
class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key, this.initialFired = false});

  final bool initialFired;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final p = context.palette;

    if (auth.isGuest) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(MizanSpacing.x6),
          child: MizanCard(
            margin: const EdgeInsets.all(4),
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_outlined, size: 48, color: p.gold),
                  const SizedBox(height: MizanSpacing.x3),
                  Text(tr('التنبيهات محتاجة حساب', 'Alerts need an account'),
                      style: TextStyle(
                          color: p.text, fontSize: MizanType.s20, fontWeight: FontWeight.w600)),
                  const SizedBox(height: MizanSpacing.x2),
                  Text(tr('سجل الدخول عشان تحفظ تنبيهاتك وتديرها من أي جهاز', 'Sign in to save and manage your alerts on any device'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.6)),
                  const SizedBox(height: MizanSpacing.x4),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.gold,
                      foregroundColor: p.onGold,
                      minimumSize: const Size(double.infinity, 44),
                    ),
                    onPressed: () => context.push('/login'),
                    child: Text(tr('سجل الدخول', 'Sign in')),
                  ),
                  TextButton(
                    onPressed: () {
                      ref.read(loginReminderDismissedProvider.notifier).dismiss('alerts');
                      context.go('/');
                    },
                    child: Text(tr('كمّل كضيف', 'Continue as guest'), style: TextStyle(color: p.muted)),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return AlertsHome(initialFired: initialFired);
  }
}
