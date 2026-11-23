import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// استرجاع كلمة السر (7.11): يطلب من الخادم رسالة فيها رابط. الرد محايد عمدًا (لا يكشف هل الإيميل مسجل).
/// الرابط يرجع للتطبيق بمخطط `app.mizan.mizan://reset-callback` فتفتح شاشة كلمة السر الجديدة (/reset-password).
/// رجوع الرابط للتطبيق على جهاز حقيقي لم يُجرَّب (لا بناء native بعد)، وإرسال الإيميل من الخادم
/// الافتراضي محدود ولا يصل إلا لعناوين فريق المشروع.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _emailFocus = FocusNode();
  String? _emailError;
  bool _busy = false;
  String? _message;
  bool _error = false;

  @override
  void dispose() {
    _email.dispose();
    _emailFocus.dispose();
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
        _message = null;
        _emailError = 'اكتب إيميل صحيح.';
      });
      _emailFocus.requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _emailError = null;
    });
    try {
      await auth.sendReset(email);
      if (!mounted) return;
      setState(() {
        _error = false;
        _message = 'لو الإيميل ده مسجل عندنا، هيوصله رابط استرجاع. بص في الوارد والسبام وافتح الرابط من الموبايل ده.';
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
              focusNode: _emailFocus,
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'الإيميل',
                errorText: _emailError,
                errorStyle: TextStyle(color: p.down),
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
            FilledButton(
              onPressed: _busy ? null : _send,
              child: Text('ابعت رابط الاسترجاع'),
            ),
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
