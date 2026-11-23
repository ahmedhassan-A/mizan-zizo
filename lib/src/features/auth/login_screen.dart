import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_gateway.dart';
import '../../data/auth_state.dart';
import '../../data/sync_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// بطاقة الدخول الزجاجية V7 (6.3): خلفية داكنة تجري فيها موجات ذهبية سائلة
/// ببطء، بطاقة زجاجية مضببة بأركان مشطوفة، عنوان بكلمة ذهبية.
/// الدخول فعلي عبر سوبا بيز لما البناء مهيأ بـ dart-define؛ غير كده بيقول بصدق إنه مش متفعل.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.startRegister = false});

  final bool startRegister;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _wave;
  late bool _register = widget.startRegister;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  String? _emailError;
  String? _passwordError;
  bool _busy = false;

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final auth = ref.read(authProvider.notifier);
    if (!auth.isConfigured) {
      messenger.showSnackBar(const SnackBar(
          content: Text('تسجيل الدخول مش متفعل في النسخة دي — الحسابات متوصلتش ببناء مهيّأ')));
      return;
    }
    final email = _email.text.trim();
    // خطأ كل حقل جنب الحقل نفسه، وأول حقل غير صالح ياخد التركيز (5.9). لا نرسل شيئًا للخادم.
    final emailBad = !email.contains('@');
    final passBad = _password.text.length < 8;
    if (emailBad || passBad) {
      setState(() {
        _emailError = emailBad ? 'اكتب إيميل صحيح' : null;
        _passwordError = passBad ? 'كلمة السر ٨ حروف على الأقل' : null;
      });
      (emailBad ? _emailFocus : _passwordFocus).requestFocus();
      return;
    }
    setState(() => _busy = true);
    try {
      if (_register) {
        final needsConfirm = await auth.signUp(email, _password.text);
        if (!mounted) return;
        if (needsConfirm) {
          messenger.showSnackBar(const SnackBar(
              content: Text('اتبعتلك رسالة تأكيد على الإيميل — أكد الأول وبعدين سجل الدخول')));
          setState(() => _register = false);
        } else {
          router.pop();
        }
      } else {
        await auth.signIn(email, _password.text);
        // مزامنة أولى بعد الدخول بلا انتظار؛ فشلها لا يمنع الدخول وتظهر حالتها في «الحساب».
        unawaited(ref.read(syncProvider.notifier).syncNow());
        if (!mounted) return;
        router.pop();
      }
    } on AuthFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(_arabic(e))));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('حصلت مشكلة في الاتصال — جرب تاني')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _arabic(AuthFailure e) {
    switch (e.code) {
      case 'invalid_credentials':
        return 'الإيميل أو كلمة السر غلط';
      case 'email_not_confirmed':
        return 'لازم تأكد الإيميل الأول من الرسالة اللي اتبعتتلك';
      case 'user_already_exists':
        return 'الإيميل ده مسجل قبل كده';
      case 'weak_password':
        return 'كلمة السر ضعيفة — اختار كلمة أقوى';
      case 'over_email_send_rate_limit':
      case 'over_request_rate_limit':
        return 'محاولات كتير — استنى شوية وجرب تاني';
      default:
        return 'تعذر إتمام العملية (${e.code ?? 'خطأ'})';
    }
  }

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
  }

  @override
  void dispose() {
    _wave.dispose();
    _email.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Scaffold(
      body: Stack(
        children: [
          // الخلفية: موجات ذهبية سائلة على شبه أسود؛ تتجمد تحت تقليل الحركة (5.7).
          Positioned.fill(
            child: reduceMotion
                ? Container(color: MizanPalette.dark.bg)
                : AnimatedBuilder(
                    animation: _wave,
                    builder: (context, _) => CustomPaint(
                      painter: _GoldWavePainter(_wave.value),
                    ),
                  ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(MizanSpacing.x6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(MizanRadii.lg),
                  child: Container(
                    // بطاقة زجاجية مضببة (تقريب أداء: سطح شبه شفاف بلا blur ثقيل).
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(MizanRadii.lg),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
                    ),
                    padding: const EdgeInsets.all(MizanSpacing.x6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text.rich(
                          TextSpan(
                            text: _register ? 'أهلًا ' : 'أهلًا ',
                            style: TextStyle(
                                color: p.text, fontSize: MizanType.s28, fontWeight: FontWeight.w600),
                            children: [
                              TextSpan(
                                text: _register ? 'بيك' : 'بعودتك', // الكلمة الذهبية (6.3)
                                style: TextStyle(color: p.gold),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: MizanSpacing.x5),
                        _field(Icons.mail_outline, 'البريد الإلكتروني', p, controller: _email, focus: _emailFocus, error: _emailError, onChanged: () => setState(() => _emailError = null)),
                        const SizedBox(height: MizanSpacing.x3),
                        _field(Icons.lock_outline, 'كلمة السر', p, obscure: true, controller: _password, focus: _passwordFocus, error: _passwordError, onChanged: () => setState(() => _passwordError = null)),
                        if (!_register)
                          Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                              onPressed: () => context.push('/forgot-password'),
                              child: Text('نسيت كلمة السر؟',
                                  style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                            ),
                          ),
                        const SizedBox(height: MizanSpacing.x3),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: p.gold,
                            foregroundColor: p.onGold,
                            minimumSize: const Size(0, 44),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(MizanRadii.pill)),
                          ),
                          onPressed: _busy ? null : _submit,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(_register ? 'إنشاء حساب' : 'تسجيل الدخول',
                                    overflow: TextOverflow.ellipsis),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_back, size: 18), // سهم يسار في RTL
                            ],
                          ),
                        ),
                        const SizedBox(height: MizanSpacing.x3),
                        TextButton(
                          onPressed: () => setState(() => _register = !_register),
                          child: Text(
                            _register ? 'عندك حساب؟ سجل الدخول' : 'جديد هنا؟ اعمل حساب',
                            style: TextStyle(color: p.gold, fontSize: MizanType.s14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: IconButton(
                icon: Icon(Icons.close, color: p.muted),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(IconData icon, String label, MizanPalette p, {bool obscure = false, TextEditingController? controller, FocusNode? focus, String? error, VoidCallback? onChanged}) {
    return TextField(
      controller: controller,
      focusNode: focus,
      onChanged: (_) => onChanged?.call(),
      obscureText: obscure,
      textDirection: TextDirection.rtl,
      style: TextStyle(color: p.text),
      decoration: InputDecoration(
        hintText: label,
        errorText: error,
        errorStyle: TextStyle(color: p.down),
        hintStyle: TextStyle(color: p.faint),
        prefixIcon: Icon(icon, color: p.faint, size: 20),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.04),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MizanRadii.md),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(MizanRadii.md),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
      ),
    );
  }
}

/// موجات ذهبية سائلة بطيئة (6.3) — transform فقط ضمن ميزانية الحركة.
class _GoldWavePainter extends CustomPainter {
  _GoldWavePainter(this.t);

  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0A0C0F));
    for (var layer = 0; layer < 3; layer++) {
      final paint = Paint()
        ..color = MizanPalette.dark.gold.withValues(alpha: 0.05 + layer * 0.02)
        ..style = PaintingStyle.fill;
      final path = Path()..moveTo(0, size.height);
      final baseY = size.height * (0.45 + layer * 0.15);
      for (var x = 0.0; x <= size.width; x += 8) {
        final y = baseY +
            math.sin((x / size.width * 2 * math.pi) + t * 2 * math.pi + layer * 1.7) * 28 -
            layer * 12.0;
        path.lineTo(x, y);
      }
      path
        ..lineTo(size.width, size.height)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_GoldWavePainter old) => old.t != t;
}
