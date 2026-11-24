import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_gateway.dart' show AuthFailure;
import '../../data/auth_state.dart';
import '../../data/sync_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// الحساب: دخول/خروج ومزامنة يدوية. الضيف لا يُرسل منه شيء.
class AccountPanel extends ConsumerWidget {
  const AccountPanel({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text(
            'هتخرج من الحساب. بياناتك المزامنة محفوظة على السيرفر، وبيانات الحساب على الجهاز ده مش هتظهر لغاية ما تدخل تاني. أي تغيير ماتزامنش لسه هيفضل على الجهاز.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('اخرج')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(authProvider.notifier).signOut();
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('الخروج ماكملش. جرّب تاني.')));
      }
    }
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const DeleteAccountDialog(),
    );
    if (password == null) return;
    try {
      await ref.read(authProvider.notifier).deleteAccount(password);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('اتمسح حسابك وبياناته من السيرفر. البيانات اللي على الجهاز ده فضلت زي ما هي.')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is AuthFailure
                ? 'الحذف ماكملش: ${e.message}. حسابك لسه زي ما هو.'
                : 'الحذف ماكملش. حسابك لسه زي ما هو، جرّب تاني.')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final auth = ref.watch(authProvider);
    if (auth.isGuest) {
      return ListTile(
        leading: Icon(Icons.login, color: p.gold, size: 20),
        title: Text('تسجيل الدخول', style: TextStyle(color: p.text)),
        trailing: Icon(Icons.chevron_left, color: p.faint, size: 20),
        onTap: () => context.push('/login'),
      );
    }
    final sync = ref.watch(syncProvider);
    final canSync = ref.watch(remoteStoreProvider) != null && sync.phase != SyncPhase.running;
    final lastOk = sync.lastOkAt;
    final subtitle = switch (sync.phase) {
      SyncPhase.running => 'بيزامن...',
      _ => sync.message ?? (lastOk == null ? 'لسه ماتزامنش في الجلسة دي.' : null),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: Icon(Icons.person_outline, color: p.gold, size: 20),
          title: Text(auth.email ?? 'حسابك', style: TextStyle(color: p.text)),
        ),
        ListTile(
          leading: Icon(Icons.sync, color: p.gold, size: 20),
          title: Text('زامن دلوقتي', style: TextStyle(color: canSync ? p.text : p.faint)),
          subtitle: subtitle == null
              ? null
              : Text(subtitle,
                  style: TextStyle(color: sync.phase == SyncPhase.failed ? p.down : p.faint, fontSize: MizanType.s12)),
          onTap: canSync ? () => ref.read(syncProvider.notifier).syncNow() : null,
        ),
        if ((ref.watch(conflictsProvider).value ?? const []).any((c) => !c.seen))
          ListTile(
            key: const Key('conflicts-entry'),
            leading: Icon(Icons.rule_folder_outlined, color: p.down, size: 20),
            title: Text(
                'تعارضات للمراجعة (${(ref.watch(conflictsProvider).value ?? const []).where((c) => !c.seen).length})',
                style: TextStyle(color: p.text)),
            subtitle: Text('نسختك اللي خسرت محفوظة، راجعها أو رجّعها.',
                style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
            trailing: Icon(Icons.chevron_left, color: p.faint, size: 20),
            onTap: () => context.push('/sync-conflicts'),
          ),
        ListTile(
          leading: Icon(Icons.logout, color: p.gold, size: 20),
          title: Text('تسجيل الخروج', style: TextStyle(color: p.text)),
          onTap: () => _signOut(context, ref),
        ),
        if (ref.watch(accountDeletionEnabledProvider) && ref.watch(accountDeleterProvider) != null)
          ListTile(
            key: const Key('delete-account-entry'),
            leading: Icon(Icons.delete_forever_outlined, color: p.down, size: 20),
            title: Text('حذف الحساب نهائيًا', style: TextStyle(color: p.down)),
            onTap: () => _deleteAccount(context, ref),
          ),
      ],
    );
  }
}

/// تأكيد حذف الحساب: لازم المستخدم يكتب كلمة التأكيد بنفسه؛ الزر مقفول قبلها.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  static const confirmWord = 'احذف';

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _c = TextEditingController();
  final _pw = TextEditingController();

  @override
  void dispose() {
    _pw.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final ready = _c.text.trim() == DeleteAccountDialog.confirmWord && _pw.text.isNotEmpty;
    return AlertDialog(
      title: const Text('حذف الحساب نهائيًا'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
                'هيتمسح حسابك وكل بياناتك المزامنة من السيرفر (المحفظة والمبيعات والأهداف والتنبيهات وسجل الزكاة) وماينفعش نرجعها. النسخ الاحتياطية اللي حفظتها بنفسك مش بتتمسح، والبيانات اللي على الجهاز ده بتفضل.'),
            const SizedBox(height: MizanSpacing.x3),
            Text('اكتب «${DeleteAccountDialog.confirmWord}» للتأكيد', style: TextStyle(color: p.faint)),
            TextField(
              key: const Key('delete-confirm-field'),
              controller: _c,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: MizanSpacing.x3),
            Text('اكتب كلمة السر بتاعتك للتأكيد', style: TextStyle(color: p.faint)),
            TextField(
              key: const Key('delete-password-field'),
              controller: _pw,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        TextButton(
          key: const Key('delete-confirm-button'),
          onPressed: ready ? () => Navigator.pop(context, _pw.text) : null,
          child: Text('احذف حسابي', style: TextStyle(color: ready ? p.down : p.faint)),
        ),
      ],
    );
  }
}
