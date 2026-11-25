import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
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
        title: Text(tr('تسجيل الخروج', 'Sign out')),
        content: Text(
            tr('هتخرج من الحساب. بياناتك المزامنة محفوظة على السيرفر، وبيانات الحساب على الجهاز ده مش هتظهر لغاية ما تدخل تاني. أي تغيير ماتزامنش لسه هيفضل على الجهاز.', 'You will sign out. Your synced data stays on the server, and this account\'s data on this device will be hidden until you sign in again. Any change that has not synced yet stays on the device.')),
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
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(tr('الخروج ماكملش. جرّب تاني.', 'Sign-out didn\'t complete. Try again.'))));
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
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(tr('اتمسح حسابك وبياناته من السيرفر. البيانات اللي على الجهاز ده فضلت زي ما هي.', 'Your account and its data were deleted from the server. The data on this device was left as it is.'))));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(e is AuthFailure
                ? tr('الحذف ماكملش: ${e.message}. حسابك لسه زي ما هو.', 'Deletion didn\'t complete: ${e.message}. Your account is unchanged.')
                : tr('الحذف ماكملش. حسابك لسه زي ما هو، جرّب تاني.', 'Deletion didn\'t complete. Your account is unchanged, try again.'))));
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
        title: Text(tr('تسجيل الدخول', 'Sign in'), style: TextStyle(color: p.text)),
        trailing: Icon(UiLang.chevron, color: p.faint, size: 20),
        onTap: () => context.push('/login'),
      );
    }
    final sync = ref.watch(syncProvider);
    final canSync = ref.watch(remoteStoreProvider) != null && sync.phase != SyncPhase.running;
    final lastOk = sync.lastOkAt;
    final subtitle = switch (sync.phase) {
      SyncPhase.running => tr('بيزامن...', 'Syncing...'),
      _ => sync.message ?? (lastOk == null ? tr('لسه ماتزامنش في الجلسة دي.', 'Not synced yet in this session.') : null),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          leading: Icon(Icons.person_outline, color: p.gold, size: 20),
          title: Text(auth.email ?? tr('حسابك', 'Your account'), style: TextStyle(color: p.text)),
        ),
        ListTile(
          leading: Icon(Icons.sync, color: p.gold, size: 20),
          title: Text(tr('زامن دلوقتي', 'Sync now'), style: TextStyle(color: canSync ? p.text : p.faint)),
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
                tr('تعارضات للمراجعة (${(ref.watch(conflictsProvider).value ?? const []).where((c) => !c.seen).length})', 'Conflicts to review (${(ref.watch(conflictsProvider).value ?? const []).where((c) => !c.seen).length})'),
                style: TextStyle(color: p.text)),
            subtitle: Text(tr('نسختك اللي خسرت محفوظة، راجعها أو رجّعها.', 'The version that lost is kept. Review it or restore it.'),
                style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
            trailing: Icon(UiLang.chevron, color: p.faint, size: 20),
            onTap: () => context.push('/sync-conflicts'),
          ),
        ListTile(
          leading: Icon(Icons.logout, color: p.gold, size: 20),
          title: Text(tr('تسجيل الخروج', 'Sign out'), style: TextStyle(color: p.text)),
          onTap: () => _signOut(context, ref),
        ),
        if (ref.watch(accountDeletionEnabledProvider) && ref.watch(accountDeleterProvider) != null)
          ListTile(
            key: const Key('delete-account-entry'),
            leading: Icon(Icons.delete_forever_outlined, color: p.down, size: 20),
            title: Text(tr('حذف الحساب نهائيًا', 'Delete account permanently'), style: TextStyle(color: p.down)),
            onTap: () => _deleteAccount(context, ref),
          ),
      ],
    );
  }
}

/// تأكيد حذف الحساب: لازم المستخدم يكتب كلمة التأكيد بنفسه؛ الزر مقفول قبلها.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  static const confirmWord = 'احذف';  // l10n-ok: Arabic confirmation word (data); English UI prompts for DELETE and accepts() takes both — deliberate design

  /// الكلمة الإنجليزية المقبولة بدلها في وضع الإنجليزية (الكلمة العربية تظل مقبولة دائمًا).
  static const confirmWordEn = 'DELETE';

  static bool accepts(String typed, {required bool english}) {
    final t = typed.trim();
    return t == confirmWord || (english && t.toUpperCase() == confirmWordEn);
  }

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
    final ready = DeleteAccountDialog.accepts(_c.text, english: UiLang.english) && _pw.text.isNotEmpty;
    return AlertDialog(
      title: Text(tr('حذف الحساب نهائيًا', 'Delete account permanently')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                tr('هيتمسح حسابك وكل بياناتك المزامنة من السيرفر (المحفظة والمبيعات والأهداف والتنبيهات وسجل الزكاة) وماينفعش نرجعها. النسخ الاحتياطية اللي حفظتها بنفسك مش بتتمسح، والبيانات اللي على الجهاز ده بتفضل.', 'Your account and all your synced data will be deleted from the server (wallet, sales, goals, alerts and zakat history) and cannot be recovered. Backups you saved yourself are not deleted, and the data on this device stays.')),
            const SizedBox(height: MizanSpacing.x3),
            Text(tr('اكتب «${DeleteAccountDialog.confirmWord}» للتأكيد', 'Type "${DeleteAccountDialog.confirmWordEn}" to confirm'), style: TextStyle(color: p.faint)),
            TextField(
              key: const Key('delete-confirm-field'),
              controller: _c,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: MizanSpacing.x3),
            Text(tr('اكتب كلمة السر بتاعتك للتأكيد', 'Type your password to confirm'), style: TextStyle(color: p.faint)),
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
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('إلغاء', 'Cancel'))),
        TextButton(
          key: const Key('delete-confirm-button'),
          onPressed: ready ? () => Navigator.pop(context, _pw.text) : null,
          child: Text(tr('احذف حسابي', 'Delete my account'), style: TextStyle(color: ready ? p.down : p.faint)),
        ),
      ],
    );
  }
}
