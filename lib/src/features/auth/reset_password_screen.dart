import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_gateway.dart';
import '../../data/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// كلمة السر الجديدة بعد فتح رابط الاسترجاع. تعمل فقط لو فيه جلسة استرجاع من الرابط؛
/// بدونها نقول للمستخدم يفتح الرابط من الإيميل (لا نغيّر شيئًا بلا جلسة).
class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _pass = TextEditingController();
  final _again = TextEditingController();
  final _passFocus = FocusNode();
  final _againFocus = FocusNode();
  String? _passError;
  String? _againError;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _pass.dispose();
    _again.dispose();
    _passFocus.dispose();
    _againFocus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_pass.text.length < 8) {
      setState(() {
        _message = null;
        _passError = tr('كلمة السر ٨ حروف على الأقل.', 'The password must be at least 8 characters.');
        _againError = null;
      });
      _passFocus.requestFocus();
      return;
    }
    if (_pass.text != _again.text) {
      setState(() {
        _message = null;
        _passError = null;
        _againError = tr('الكلمتين مش متطابقتين.', 'The two passwords do not match.');
      });
      _againFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _passError = null;
      _againError = null;
    });
    try {
      await ref.read(authProvider.notifier).setNewPassword(_pass.text);
      if (!mounted) return;
      context.go('/');
    } on AuthFailure {
      if (!mounted) return;
      setState(() => _message = tr('ماقدرناش نغيّر كلمة السر. افتح رابط الاسترجاع من الإيميل تاني.', 'We couldn\'t change the password. Open the recovery link from the email again.'));
    } catch (_) {
      if (!mounted) return;
      setState(() => _message = tr('حصلت مشكلة. جرّب بعد شوية.', 'Something went wrong. Try again shortly.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasSession = ref.watch(authProvider).status == AuthStatus.signedIn;
    return Scaffold(
      appBar: AppBar(title: Text(tr('كلمة سر جديدة', 'New password'))),
      body: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: hasSession
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const Key('reset-new-password'),
                    controller: _pass,
                    focusNode: _passFocus,
                    onChanged: (_) {
                      if (_passError != null) setState(() => _passError = null);
                    },
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: tr('كلمة السر الجديدة', 'New password'), errorText: _passError, errorStyle: TextStyle(color: p.down)),
                  ),
                  const SizedBox(height: MizanSpacing.x3),
                  TextField(
                    key: const Key('reset-again'),
                    controller: _again,
                    focusNode: _againFocus,
                    onChanged: (_) {
                      if (_againError != null) setState(() => _againError = null);
                    },
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(labelText: tr('اكتبها تاني', 'Type it again'), errorText: _againError, errorStyle: TextStyle(color: p.down)),
                  ),
                  const SizedBox(height: MizanSpacing.x3),
                  FilledButton(
                    key: const Key('reset-save'),
                    onPressed: _busy ? null : _save,
                    child: Text(tr('غيّر كلمة السر', 'Change password')),
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: MizanSpacing.x3),
                    Text(_message!, style: TextStyle(color: p.down, fontSize: MizanType.s14, height: 1.7)),
                  ],
                ],
              )
            : Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(tr('افتح رابط الاسترجاع اللي وصلك في الإيميل من الموبايل ده، وهتيجي هنا.', 'Open the recovery link from your email on this phone and you will land here.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7)),
                  const SizedBox(height: MizanSpacing.x3),
                  TextButton(
                    key: const Key('reset-request-new-link'),
                    onPressed: () => context.go('/forgot-password'),
                    child: Text(tr('اطلب رابط استرجاع جديد', 'Request a new recovery link')),
                  ),
                ]),
              ),
      ),
    );
  }
}
