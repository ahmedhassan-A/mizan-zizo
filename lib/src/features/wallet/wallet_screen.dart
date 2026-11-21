import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// المحفظة (7.4): خلف حساب بقرار المالك المحسوم (19.1) —
/// لا كتابة محلية للضيف في البيانات الشخصية. الربط بسوبا بيز قيد التجهيز.
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    final p = context.palette;

    if (auth.isGuest) {
      return _LoginGate(
        icon: Icons.account_balance_wallet_outlined,
        title: 'محفظتك محتاجة حساب',
        reason: 'سجل الدخول عشان تحفظ محفظتك وتشوفها من أي جهاز',
        reasonKey: 'wallet',
      );
    }

    // تُبنى شاشة المحفظة الكاملة مع تفعيل الحسابات.
    return Center(
      child: Text('المحفظة', style: TextStyle(color: p.muted)),
    );
  }
}

/// بوابة الدخول بسبب محدد لكل صفحة، قابلة للتخطي دائمًا (19.1 توجيه المالك).
class _LoginGate extends ConsumerWidget {
  const _LoginGate({
    required this.icon,
    required this.title,
    required this.reason,
    required this.reasonKey,
  });

  final IconData icon;
  final String title;
  final String reason;
  final String reasonKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x6),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(MizanSpacing.x6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 48, color: p.gold),
                const SizedBox(height: MizanSpacing.x3),
                Text(title,
                    style: TextStyle(
                        color: p.text, fontSize: MizanType.s20, fontWeight: FontWeight.w600)),
                const SizedBox(height: MizanSpacing.x2),
                Text(reason,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.6)),
                const SizedBox(height: MizanSpacing.x4),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.gold,
                    foregroundColor: const Color(0xFF17140E),
                    minimumSize: const Size(double.infinity, 44),
                  ),
                  onPressed: () => context.push('/login'),
                  child: const Text('سجل الدخول'),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(loginReminderDismissedProvider.notifier).dismiss(reasonKey);
                    context.go('/');
                  },
                  child: Text('كمّل كضيف', style: TextStyle(color: p.muted)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
