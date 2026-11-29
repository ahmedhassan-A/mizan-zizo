import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui_lang.dart';
import '../../data/auth_state.dart';
import '../../theme/app_theme.dart';

/// دايرة الحساب أعلى الرئيسية: قايمة بدخول/تسجيل أو الحساب والإعدادات والخروج.
/// الضيف يشوف الدخول وإنشاء الحساب، والمسجّل يشوف إيميله والإعدادات والخروج (بتأكيد).
class AccountMenuButton extends ConsumerWidget {
  const AccountMenuButton({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('تسجيل الخروج', 'Sign out')),
        content: Text(tr('هتخرج من الحساب. بياناتك المزامنة محفوظة على السيرفر.', 'You will sign out. Your synced data stays on the server.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('إلغاء', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('اخرج', 'Sign out'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(authProvider.notifier).signOut();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('الخروج ماكملش. جرّب تاني.', 'Sign-out didn\'t complete. Try again.'))));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final auth = ref.watch(authProvider);
    final signedIn = !auth.isGuest;
    final initial = (auth.email != null && auth.email!.isNotEmpty) ? auth.email!.substring(0, 1).toUpperCase() : null;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: PopupMenuButton<String>(
        tooltip: tr('الحساب', 'Account'),
        onSelected: (v) {
          switch (v) {
            case 'login':
              context.push('/login');
            case 'register':
              context.push('/register');
            case 'settings':
              context.push('/settings');
            case 'logout':
              _signOut(context, ref);
          }
        },
        itemBuilder: (c) => [
          if (signedIn)
            PopupMenuItem<String>(enabled: false, child: Text(auth.email ?? tr('حسابك', 'Your account'), style: TextStyle(color: p.muted))),
          if (!signedIn) PopupMenuItem<String>(value: 'login', child: Text(tr('تسجيل الدخول', 'Sign in'))),
          if (!signedIn) PopupMenuItem<String>(value: 'register', child: Text(tr('إنشاء حساب', 'Create account'))),
          PopupMenuItem<String>(value: 'settings', child: Text(signedIn ? tr('الحساب والإعدادات', 'Account and settings') : tr('الإعدادات', 'Settings'))),
          if (signedIn) PopupMenuItem<String>(value: 'logout', child: Text(tr('تسجيل الخروج', 'Sign out'))),
        ],
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: p.surface2, border: Border.all(color: signedIn ? p.gold : p.hairline, width: signedIn ? 1.5 : 1)),
          child: initial != null
              ? Text(initial, style: TextStyle(color: p.gold, fontWeight: FontWeight.w700))
              : Icon(Icons.person_outline, size: 20, color: p.muted),
        ),
      ),
    );
  }
}
