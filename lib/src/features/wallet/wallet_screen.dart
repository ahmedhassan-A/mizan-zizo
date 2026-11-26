import '../home/ingot_illustration.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'wallet_home.dart';
import '../widgets/mizan_widgets.dart';

/// المحفظة (7.4): خلف حساب بقرار المالك المحسوم (19.1) —
/// لا كتابة محلية للضيف في البيانات الشخصية. الربط بسوبا بيز قيد التجهيز.
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key, this.fromWeekly = false});

  /// وصول من إشعار الملخص الأسبوعي (‎/wallet?from=weekly): يظهر بطاقة الملخص حتى لو اتحفت هالأسبوع.
  final bool fromWeekly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);

    if (auth.isGuest) {
      return _LoginGate(
        icon: Icons.account_balance_wallet_outlined,
        title: tr('محفظتك محتاجة حساب', 'Your wallet needs an account'),
        reason: tr('كضيف تقدر تتصفح الأسعار وتستخدم الحاسبات. إضافة قطع للمحفظة وحفظها وتشوفها من أي جهاز محتاجة حساب.', 'As a guest you can browse prices and use the calculators. Adding pieces to your wallet, saving them and seeing them on any device needs an account.'),
        reasonKey: 'wallet',
      );
    }

    return WalletHome(fromWeekly: fromWeekly);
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
    // يمرَّر المحتوى عند الخط الكبير/الشاشة القصيرة بدل أن يفيض، ويُترك أسفله فراغ الشريط السفلي.
    final navRoom = MediaQuery.paddingOf(context).bottom;
    return Center(
      child: SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            MizanSpacing.x6, MizanSpacing.x6, MizanSpacing.x6, MizanSpacing.x6 + navRoom),
        child: MizanCard(
          margin: const EdgeInsets.all(4),
          child: Padding(
            padding: const EdgeInsets.all(MizanSpacing.x6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Mizan3dIcon(
                  name: 'lock',
                  size: 56,
                  fallback: Icon(icon, size: 48, color: p.gold),
                  scaledFallback: Icon(icon, size: 48, color: p.gold),
                ),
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
                    foregroundColor: p.onGold,
                    minimumSize: const Size(double.infinity, 44),
                  ),
                  onPressed: () => context.push('/login'),
                  child: Text(tr('سجل الدخول', 'Sign in')),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(loginReminderDismissedProvider.notifier).dismiss(reasonKey);
                    context.go('/');
                  },
                  child: Text(tr('كمّل كضيف', 'Continue as guest'), style: TextStyle(color: p.muted)),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}
