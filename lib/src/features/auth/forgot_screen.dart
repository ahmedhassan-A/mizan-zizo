import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_gateway.dart';
import '../../data/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// استرجاع كلمة السر (7.11) داخل التطبيق بلا روابط عميقة: (1) الإيميل، الرد محايد عمدًا
/// (لا يكشف هل الإيميل مسجل)؛ (2) الرمز الذي وصل بالإيميل + كلمة سر جديدة، فيدخل المستخدم.
/// يتطلب أن قالب رسالة الاسترجاع في الخادم يعرض الرمز (انظر docs/SUPABASE.md).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _newPass = TextEditingController();
  bool _codeStep = false;
  bool _busy = false;
  String? _message;
  bool _error = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _newPass.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final auth = ref.read(authProvider.notifier);
    if (!auth.isConfigured) {
      setState(() {
        _error = true;
        _message = 'الحسابات مش متفعلة في النسخة دي.';
      });
      return;
    }
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() {
        _error = true;
        _message = 'اكتب إيميل صحيح.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await auth.sendReset(email);
      if (!mounted) return;
      setState(() {
        _error = false;
        _codeStep = true;
        _message = 'لو الإيميل ده مسجل عندنا، هيوصله رمز استرجاع. بص في الوارد والسبام واكتب الرمز تحت.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = 'ماقدرناش نبعت الرسالة دلوقتي. جرّب بعد شوية.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    if (_code.text.trim().length < 6 || _newPass.text.length < 8) {
      setState(() {
        _error = true;
        _message = 'اكتب الرمز وكلمة سر جديدة ٨ حروف على الأقل.';
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(authProvider.notifier).completeReset(_email.text, _code.text, _newPass.text);
      if (!mounted) return;
      context.go('/');
    } on AuthFailure {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = 'الرمز غلط أو انتهت صلاحيته. اطلب رمز جديد.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = 'ماقدرناش نغيّر كلمة السر دلوقتي. جرّب بعد شوية.';
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('استرجاع كلمة السر')),
      body: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'الإيميل'),
            ),
            const SizedBox(height: MizanSpacing.x3),
            FilledButton(
              onPressed: _busy ? null : _send,
              child: Text(_codeStep ? 'ابعت رمز جديد' : 'ابعت رمز الاسترجاع'),
            ),
            if (_codeStep) ...[
              const SizedBox(height: MizanSpacing.x3),
              TextField(
                key: const Key('reset-code'),
                controller: _code,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الرمز اللي وصلك'),
              ),
              const SizedBox(height: MizanSpacing.x3),
              TextField(
                key: const Key('reset-new-password'),
                controller: _newPass,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'كلمة السر الجديدة'),
              ),
              const SizedBox(height: MizanSpacing.x3),
              FilledButton(
                key: const Key('reset-complete'),
                onPressed: _busy ? null : _complete,
                child: const Text('غيّر كلمة السر'),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: MizanSpacing.x3),
              Text(_message!,
                  style: TextStyle(color: _error ? p.down : p.muted, fontSize: MizanType.s14, height: 1.7)),
            ],
            const SizedBox(height: MizanSpacing.x3),
            TextButton(onPressed: () => context.go('/login'), child: const Text('ارجع لتسجيل الدخول')),
          ],
        ),
      ),
    );
  }
}
