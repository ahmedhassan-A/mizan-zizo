import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui_lang.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_gateway.dart';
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
  // خطوة الكود: بعد إرسال الكود بالإيميل (لو البوابة تدعم الاسترجاع بالكود).
  bool _codeStep = false;
  final _code = TextEditingController();
  final _pass = TextEditingController();
  final _again = TextEditingController();
  String? _codeError;
  String? _passError;
  String? _againError;

  @override
  void dispose() {
    _code.dispose();
    _pass.dispose();
    _again.dispose();
    _email.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final auth = ref.read(authProvider.notifier);
    if (!auth.isConfigured) {
      setState(() {
        _error = true;
        _message = tr('الحسابات مش متفعلة في النسخة دي.', 'Accounts are not enabled in this version.');
      });
      return;
    }
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() {
        _message = null;
        _emailError = tr('اكتب إيميل صحيح.', 'Enter a valid email.');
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
      if (auth.codeResetAvailable) {
        setState(() {
          _error = false;
          _codeStep = true;
          _message = tr('لو الإيميل ده مسجل عندنا، هيوصله كود. اكتب الكود وكلمة السر الجديدة تحت. بص في الوارد والسبام.', 'If this email is registered with us, a code will be sent to it. Enter the code and a new password below. Check your inbox and spam.');
        });
        return;
      }
      setState(() {
        _error = false;
        _message = tr('لو الإيميل ده مسجل عندنا، هيوصله رابط استرجاع. بص في الوارد والسبام وافتح الرابط من الموبايل ده.', 'If this email is registered with us, a recovery link will be sent to it. Check your inbox and spam, and open the link on this phone.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = tr('ماقدرناش نبعت الرسالة دلوقتي. جرّب بعد شوية.', 'We couldn\'t send the message right now. Try again shortly.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final code = _code.text.trim();
    String? ce, pe, ae;
    if (!RegExp(r'^\d{6,8}$').hasMatch(code)) ce = tr('اكتب الكود اللي وصلك (أرقام فقط).', 'Enter the code from the email (digits only).');
    if (_pass.text.length < 8) pe = tr('كلمة السر ٨ حروف على الأقل.', 'The password must be at least 8 characters.');
    if (pe == null && _pass.text != _again.text) ae = tr('الكلمتين مش متطابقتين.', 'The two passwords do not match.');
    if (ce != null || pe != null || ae != null) {
      setState(() {
        _codeError = ce;
        _passError = pe;
        _againError = ae;
        _message = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _codeError = _passError = _againError = null;
    });
    try {
      await ref.read(authProvider.notifier).resetWithCode(_email.text.trim(), code, _pass.text);
      if (!mounted) return;
      context.go('/');
    } on AuthFailure {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = tr('الكود غلط أو منتهي. اطلب كود جديد وجرّب تاني.', 'The code is wrong or expired. Request a new code and try again.');
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _message = tr('حصلت مشكلة. جرّب بعد شوية.', 'Something went wrong. Try again shortly.');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(title: Text(tr('استرجاع كلمة السر', 'Recover password'))),
      // عمود ثابت كان يفيض أسفل الشاشة عند تكبير الخط على عرض ضيق (8px عربي، 152px
      // إنجليزي مع رسالة النجاح الطويلة) — تمرير عمودي كشاشة الدخول (مراجعة إثباتات 144).
      body: SingleChildScrollView(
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
                labelText: tr('الإيميل', 'Email'),
                errorText: _emailError,
                errorStyle: TextStyle(color: p.down),
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
            FilledButton(
              onPressed: _busy ? null : _send,
              child: Text(_codeStep
                  ? tr('ابعت كود جديد', 'Send a new code')
                  : ref.read(authProvider.notifier).codeResetAvailable
                      ? tr('ابعت كود الاسترجاع', 'Send recovery code')
                      : tr('ابعت رابط الاسترجاع', 'Send recovery link')),
            ),
            if (_codeStep) ...[
              const SizedBox(height: MizanSpacing.x4),
              TextField(
                key: const Key('forgot-code'),
                controller: _code,
                onChanged: (_) {
                  if (_codeError != null) setState(() => _codeError = null);
                },
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('الكود', 'Code'), errorText: _codeError, errorStyle: TextStyle(color: p.down)),
              ),
              const SizedBox(height: MizanSpacing.x3),
              TextField(
                key: const Key('forgot-new-password'),
                controller: _pass,
                onChanged: (_) {
                  if (_passError != null) setState(() => _passError = null);
                },
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('كلمة السر الجديدة', 'New password'), errorText: _passError, errorStyle: TextStyle(color: p.down)),
              ),
              const SizedBox(height: MizanSpacing.x3),
              TextField(
                key: const Key('forgot-again'),
                controller: _again,
                onChanged: (_) {
                  if (_againError != null) setState(() => _againError = null);
                },
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(labelText: tr('اكتبها تاني', 'Type it again'), errorText: _againError, errorStyle: TextStyle(color: p.down)),
              ),
              const SizedBox(height: MizanSpacing.x3),
              FilledButton(
                key: const Key('forgot-confirm'),
                onPressed: _busy ? null : _confirm,
                child: Text(tr('غيّر كلمة السر', 'Change password')),
              ),
            ],
            if (_message != null) ...[
              const SizedBox(height: MizanSpacing.x3),
              Text(_message!,
                  style: TextStyle(color: _error ? p.down : p.muted, fontSize: MizanType.s14, height: 1.7)),
            ],
            const SizedBox(height: MizanSpacing.x3),
            TextButton(onPressed: () => context.go('/login'), child: Text(tr('ارجع لتسجيل الدخول', 'Back to sign in'))),
          ],
        ),
      ),
    );
  }
}
