import 'dart:async';
import '../../core/ui_lang.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/auth_gateway.dart';
import '../../data/auth_state.dart';
import '../../data/sync_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// بطاقة الدخول الزجاجية V7 (6.3، إعادة تصميم 27 نوفمبر): خلفية سوداء فيها شرائط ذهبية وفضية
/// منحنية تتحرك ببطء، بطاقة زجاجية بزاويتين مشطوفتين، زر أصفر ذهبي، وانتقال «دخول ↔ إنشاء حساب»:
/// المحتوى يتلاشى، البطاقة تبقى لوحًا فارغًا بشارة مضيئة وتتغير مقاسها، ثم يظهر المحتوى الجديد.
/// الدخول فعلي عبر سوبا بيز لما البناء مهيأ بـ dart-define؛ غير كده بيقول بصدق إنه مش متفعل.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.startRegister = false});

  final bool startRegister;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> with TickerProviderStateMixin {
  late final AnimationController _wave;
  late final AnimationController _content; // 1 = المحتوى ظاهر، 0 = لوح فارغ
  late bool _register = widget.startRegister;
  bool _switching = false;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  String? _emailError;
  String? _passwordError;
  String? _confirmError;
  bool _busy = false;
  bool _showPassword = false;

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final auth = ref.read(authProvider.notifier);
    if (!auth.isConfigured) {
      messenger.showSnackBar(SnackBar(
          content: Text(tr('تسجيل الدخول مش متفعل في النسخة دي — الحسابات متوصلتش ببناء مهيّأ', 'Sign-in is not enabled in this version: accounts are not connected to a configured build'))));
      return;
    }
    final email = _email.text.trim();
    // خطأ كل حقل جنب الحقل نفسه، وأول حقل غير صالح ياخد التركيز (5.9). لا نرسل شيئًا للخادم.
    final emailBad = !email.contains('@');
    final passBad = _password.text.length < 8;
    final confirmBad = _register && _confirm.text != _password.text;
    if (emailBad || passBad || confirmBad) {
      setState(() {
        _emailError = emailBad ? tr('اكتب إيميل صحيح', 'Enter a valid email') : null;
        _passwordError = passBad ? tr('كلمة السر ٨ حروف على الأقل', 'The password must be at least 8 characters') : null;
        _confirmError = confirmBad && !passBad ? tr('كلمتا السر مش متطابقتين', 'The passwords do not match') : null;
      });
      (emailBad ? _emailFocus : (passBad ? _passwordFocus : _confirmFocus)).requestFocus();
      return;
    }
    setState(() => _busy = true);
    try {
      if (_register) {
        final needsConfirm = await auth.signUp(email, _password.text);
        if (!mounted) return;
        if (needsConfirm) {
          messenger.showSnackBar(SnackBar(
              content: Text(tr('اتبعتلك رسالة تأكيد على الإيميل — أكد الأول وبعدين سجل الدخول', 'We sent you a confirmation email. Confirm first, then sign in'))));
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
      messenger.showSnackBar(SnackBar(content: Text(tr('حصلت مشكلة في الاتصال — جرب تاني', 'Connection problem. Try again'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _arabic(AuthFailure e) {
    switch (e.code) {
      case 'invalid_credentials':
        return tr('الإيميل أو كلمة السر غلط', 'Wrong email or password');
      case 'email_not_confirmed':
        return tr('لازم تأكد الإيميل الأول من الرسالة اللي اتبعتتلك', 'You must confirm your email first from the message we sent');
      case 'user_already_exists':
        return tr('الإيميل ده مسجل قبل كده', 'This email is already registered');
      case 'weak_password':
        return tr('كلمة السر ضعيفة — اختار كلمة أقوى', 'Weak password. Choose a stronger one');
      case 'over_email_send_rate_limit':
      case 'over_request_rate_limit':
        return tr('محاولات كتير — استنى شوية وجرب تاني', 'Too many attempts. Wait a bit and try again');
      default:
        return tr('تعذر إتمام العملية (${e.code ?? 'خطأ'})', 'Couldn\'t complete the operation (${e.code ?? 'error'})');
    }
  }

  Future<void> _google() async {
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authProvider.notifier);
    if (!auth.isConfigured) {
      messenger.showSnackBar(SnackBar(content: Text(tr('تسجيل الدخول مش متفعل في النسخة دي', 'Sign-in is not enabled in this version'))));
      return;
    }
    setState(() => _busy = true);
    try {
      await auth.signInWithGoogle();
      // الجلسة بتوصل لما يرجع الرابط للتطبيق؛ الشاشة بتقفل لوحدها وقتها.
    } on AuthFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.code == 'oauth_unavailable' ? e.message : _arabic(e))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('حصلت مشكلة في الاتصال — جرب تاني', 'Connection problem. Try again'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _facebook() async {
    final messenger = ScaffoldMessenger.of(context);
    final auth = ref.read(authProvider.notifier);
    if (!auth.isConfigured) {
      messenger.showSnackBar(SnackBar(content: Text(tr('تسجيل الدخول مش متفعل في النسخة دي', 'Sign-in is not enabled in this version'))));
      return;
    }
    setState(() => _busy = true);
    try {
      await auth.signInWithFacebook();
    } on AuthFailure catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.code == 'oauth_unavailable' ? e.message : _arabic(e))));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(tr('حصلت مشكلة في الاتصال — جرب تاني', 'Connection problem. Try again'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggle() async {
    if (_switching || _busy) return;
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    FocusScope.of(context).unfocus();
    if (reduce) {
      setState(() {
        _register = !_register;
        _emailError = _passwordError = _confirmError = null;
      });
      return;
    }
    _switching = true;
    await _content.animateTo(0, duration: const Duration(milliseconds: 230), curve: Curves.easeInCubic);
    if (!mounted) return;
    setState(() {
      _register = !_register;
      _emailError = _passwordError = _confirmError = null;
    });
    // لوح فارغ مضيء لحظة بينما البطاقة تغيّر مقاسها (AnimatedSize)، ثم يظهر المحتوى الجديد.
    await Future<void>.delayed(const Duration(milliseconds: 330));
    if (!mounted) return;
    await _content.animateTo(1, duration: const Duration(milliseconds: 420), curve: Curves.easeOutCubic);
    _switching = false;
  }

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(vsync: this, duration: const Duration(seconds: 26))..repeat();
    _content = AnimationController(vsync: this, value: 1);
  }

  @override
  void dispose() {
    _wave.dispose();
    _content.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }
  bool get _light => Theme.of(context).brightness == Brightness.light;
  Color _fg(double a) => (_light ? const Color(0xFF1B1608) : Colors.white).withValues(alpha: a);
  Color get _accent => _light ? MizanPalette.light.gold : const Color(0xFFFFD84A);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    // دخول بجوجل (أو أي مسار) أنتج جلسة: نقفل الشاشة ونزامن مرة.
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev?.status != AuthStatus.signedIn && next.status == AuthStatus.signedIn && mounted) {
        unawaited(ref.read(syncProvider.notifier).syncNow());
        final r = GoRouter.of(context);
        if (r.canPop()) r.pop();
      }
    });
    return Scaffold(
      backgroundColor: _light ? MizanPalette.light.bg : const Color(0xFF07080A),
      body: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _wave,
                builder: (context, _) => _light ? const SizedBox.shrink() : CustomPaint(painter: GoldRibbonPainter(reduceMotion ? 0.18 : _wave.value)),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x5, vertical: MizanSpacing.x6),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: _glassCard(p),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: IconButton(
                icon: Icon(Icons.close, color: _fg(0.7)),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _glassCard(MizanPalette p) {
    return AnimatedBuilder(
      animation: _content,
      builder: (context, _) {
        final t = _content.value;
        return CustomPaint(
          foregroundPainter: _CardEdgePainter(glow: 1 - t, light: _light),
          child: ClipPath(
            clipper: const ChamferClipper(),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: _light ? [Colors.white.withValues(alpha: 0.95), MizanPalette.light.surface2.withValues(alpha: 0.9)] : [_fg(0.10), _fg(0.04)],
                  ),
                ),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeInOutCubic,
                  alignment: Alignment.topCenter,
                  child: Stack(
                    children: [
                      // الشارة المشطوفة المضيئة في الركن (مثل الريفرنس) تظهر مضيئة فقط والمحتوى مخفي.
                      PositionedDirectional(
                        top: 16,
                        start: 16,
                        child: _CornerBadge(glow: 1 - t),
                      ),
                      Opacity(
                        opacity: t,
                        child: Transform.scale(
                          scale: 0.97 + 0.03 * t,
                          child: IgnorePointer(ignoring: t < 0.99, child: _form(p)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _form(MizanPalette p) {
    const yellowA = Color(0xFFFFD84A);
    const yellowB = Color(0xFFF2B705);
    return Padding(
      padding: const EdgeInsets.fromLTRB(MizanSpacing.x6, 28, MizanSpacing.x6, MizanSpacing.x5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 22),
          Text.rich(
            TextSpan(
              text: _register ? tr('إنشاء ', 'Create ') : tr('أهلًا ', 'Welcome '),
              style: TextStyle(color: _fg(1), fontSize: MizanType.s28, fontWeight: FontWeight.w600),
              children: [
                TextSpan(
                  text: _register ? tr('حساب', 'Account') : tr('بعودتك', 'Back'), // الكلمة الذهبية
                  style: TextStyle(color: _accent),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _register
                ? tr('احفظ محفظتك وتنبيهاتك على كل أجهزتك', 'Keep your wallet and alerts on all your devices')
                : tr('ادخل لحسابك وكمّل من حيث وقفت', 'Sign in to pick up where you left off'),
            style: TextStyle(color: _fg(0.6), fontSize: MizanType.s14),
          ),
          const SizedBox(height: MizanSpacing.x5),
          _field(Icons.mail_outline, tr('البريد الإلكتروني', 'Email'), controller: _email, focus: _emailFocus, error: _emailError, keyboard: TextInputType.emailAddress, onChanged: () => setState(() => _emailError = null)),
          const SizedBox(height: MizanSpacing.x3),
          _field(Icons.lock_outline, tr('كلمة السر', 'Password'), obscure: !_showPassword, controller: _password, focus: _passwordFocus, error: _passwordError, suffix: _eye(), onChanged: () => setState(() => _passwordError = null)),
          if (_register) ...[
            const SizedBox(height: MizanSpacing.x3),
            _field(Icons.lock_reset_outlined, tr('تأكيد كلمة السر', 'Confirm password'), obscure: !_showPassword, controller: _confirm, focus: _confirmFocus, error: _confirmError, onChanged: () => setState(() => _confirmError = null)),
          ],
          if (!_register)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => context.push('/forgot-password'),
                child: Text(tr('نسيت كلمة السر؟', 'Forgot your password?'), style: TextStyle(color: _accent, fontSize: MizanType.s12)),
              ),
            )
          else
            const SizedBox(height: MizanSpacing.x2),
          const SizedBox(height: MizanSpacing.x2),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [yellowA, yellowB]),
              borderRadius: BorderRadius.circular(MizanRadii.md),
              boxShadow: [BoxShadow(color: yellowB.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 6))],
            ),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                foregroundColor: const Color(0xFF16120A),
                minimumSize: const Size(0, 50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MizanRadii.md)),
              ),
              onPressed: _busy ? null : _submit,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(_register ? tr('إنشاء حساب', 'Create account') : tr('تسجيل الدخول', 'Sign in'),
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: MizanType.s16)),
                  ),
                  const SizedBox(width: 8),
                  Icon(UiLang.english ? Icons.arrow_forward : Icons.arrow_back, size: 18),
                ],
              ),
            ),
          ),
          const SizedBox(height: MizanSpacing.x4),
          Row(children: [
            Expanded(child: Divider(color: _fg(0.14))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(tr('أو كمّل بـ', 'or continue with'), style: TextStyle(color: _fg(0.5), fontSize: MizanType.s12)),
            ),
            Expanded(child: Divider(color: _fg(0.14))),
          ]),
          const SizedBox(height: MizanSpacing.x3),
          OutlinedButton(
            onPressed: _busy ? null : _google,
            style: OutlinedButton.styleFrom(
              foregroundColor: _fg(1),
              minimumSize: const Size(0, 48),
              backgroundColor: _fg(0.05),
              side: BorderSide(color: _fg(0.2)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MizanRadii.md)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const _GoogleG(),
                const SizedBox(width: 10),
                Flexible(child: Text(tr('الدخول بجوجل', 'Continue with Google'), textAlign: TextAlign.center)),
              ],
            ),
          ),
          if (ref.read(authProvider.notifier).facebookAvailable) ...[
            const SizedBox(height: MizanSpacing.x2),
            OutlinedButton(
              key: const Key('login-facebook'),
              onPressed: _busy ? null : _facebook,
              style: OutlinedButton.styleFrom(
                foregroundColor: _fg(1),
                minimumSize: const Size(0, 48),
                backgroundColor: _fg(0.05),
                side: BorderSide(color: _fg(0.2)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(MizanRadii.md)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const ExcludeSemantics(child: Text('f', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, height: 1, color: Color(0xFF4C8DFF)))),
                  const SizedBox(width: 10),
                  Flexible(child: Text(tr('الدخول بفيسبوك', 'Continue with Facebook'), textAlign: TextAlign.center)),
                ],
              ),
            ),
          ],
          const SizedBox(height: MizanSpacing.x4),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _register ? tr('عندك حساب؟ ', 'Already have an account? ') : tr('جديد هنا؟ ', 'New here? '),
                  style: TextStyle(color: _fg(0.6), fontSize: MizanType.s14),
                ),
                TextButton(
                  onPressed: _toggle,
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48), padding: const EdgeInsets.symmetric(horizontal: 6)),
                  child: Text(
                    _register ? tr('سجل الدخول', 'Sign in') : tr('اعمل حساب', 'Sign up'),
                    style: TextStyle(color: _accent, fontSize: MizanType.s14, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _eye() => IconButton(
        tooltip: tr('إظهار كلمة السر', 'Show password'),
        icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: _fg(0.45), size: 20),
        onPressed: () => setState(() => _showPassword = !_showPassword),
      );

  Widget _field(IconData icon, String label,
      {bool obscure = false, TextEditingController? controller, FocusNode? focus, String? error, VoidCallback? onChanged, Widget? suffix, TextInputType? keyboard}) {
    return TextField(
      controller: controller,
      focusNode: focus,
      onChanged: (_) => onChanged?.call(),
      obscureText: obscure,
      keyboardType: keyboard,
      textDirection: TextDirection.ltr,
      style: TextStyle(color: _fg(1)),
      cursorColor: _accent,
      decoration: InputDecoration(
        hintText: label,
        errorText: error,
        errorStyle: TextStyle(color: context.palette.down),
        hintStyle: TextStyle(color: _fg(0.4)),
        prefixIcon: Icon(icon, color: _fg(0.45), size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: (_light ? Colors.white.withValues(alpha: 0.85) : Colors.black.withValues(alpha: 0.28)),
        border: _border(_fg(0.14)),
        enabledBorder: _border(_fg(0.14)),
        focusedBorder: _border(_accent.withValues(alpha: 0.8)),
      ),
    );
  }

  OutlineInputBorder _border(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(MizanRadii.md), borderSide: BorderSide(color: c));
}

/// قص مشطوف: الركن العلوي في بداية السطر والسفلي في نهايته (كما في الريفرنس).
class ChamferClipper extends CustomClipper<Path> {
  const ChamferClipper({this.cut = 26});
  final double cut;

  @override
  Path getClip(Size size) => chamferPath(size, cut);

  @override
  bool shouldReclip(ChamferClipper old) => old.cut != cut;
}

Path chamferPath(Size s, double c) => Path()
  ..moveTo(c, 0)
  ..lineTo(s.width, 0)
  ..lineTo(s.width, s.height - c)
  ..lineTo(s.width - c, s.height)
  ..lineTo(0, s.height)
  ..lineTo(0, c)
  ..close();

class _CardEdgePainter extends CustomPainter {
  _CardEdgePainter({required this.glow, this.light = false});
  final double glow;
  final bool light;

  @override
  void paint(Canvas canvas, Size size) {
    final path = chamferPath(size, 26);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = ui.Gradient.linear(Offset.zero, Offset(size.width, size.height), [
        (light ? MizanPalette.light.gold : const Color(0xFFFFD84A)).withValues(alpha: 0.55 + 0.4 * glow),
        (light ? MizanPalette.light.gold : Colors.white).withValues(alpha: light ? 0.18 : 0.10),
        (light ? MizanPalette.light.gold : Colors.white).withValues(alpha: light ? 0.18 : 0.10),
        (light ? MizanPalette.light.gold : const Color(0xFFFFD84A)).withValues(alpha: 0.45 + 0.4 * glow),
      ], const [0.0, 0.35, 0.65, 1.0]);
    canvas.drawPath(path, edge);
  }

  @override
  bool shouldRepaint(_CardEdgePainter old) => old.glow != glow || old.light != light;
}

class _CornerBadge extends StatelessWidget {
  const _CornerBadge({required this.glow});
  final double glow;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 30,
        height: 30,
        child: CustomPaint(painter: _BadgePainter(glow)),
      ),
    );
  }
}

class _BadgePainter extends CustomPainter {
  _BadgePainter(this.glow);
  final double glow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(3, 3, size.width - 6, size.height - 6);
    final path = chamferPath(r.size, 7).shift(r.topLeft);
    canvas.drawPath(path, Paint()..color = Colors.white.withValues(alpha: 0.06));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white.withValues(alpha: 0.28 + 0.4 * glow));
    if (glow > 0.02) {
      canvas.drawCircle(
        r.center,
        5 + 6 * glow,
        Paint()
          ..color = const Color(0xFFFFD84A).withValues(alpha: 0.55 * glow)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 + 4 * glow),
      );
      canvas.drawCircle(r.center, 2.4, Paint()..color = const Color(0xFFFFE27A).withValues(alpha: glow));
    }
  }

  @override
  bool shouldRepaint(_BadgePainter old) => old.glow != glow;
}

class _GoogleG extends StatelessWidget {
  const _GoogleG();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => const LinearGradient(colors: [Color(0xFF4285F4), Color(0xFFEA4335), Color(0xFFFBBC05), Color(0xFF34A853)]).createShader(r),
        child: const Text('G', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1)),
      ),
    );
  }
}

/// شرائط ذهبية وفضية منحنية على أسود، تنساب ببطء (t في 0..1 دورة كاملة). الرسم بلا blur ثقيل:
/// كل شريط يُرسم ثلاث مرات بعرض متزايد وشفافية قليلة ليبدو ناعمًا.
class GoldRibbonPainter extends CustomPainter {
  GoldRibbonPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF07080A));
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.radial(Offset(w * 0.7, h * 0.35), h * 0.8, [
            const Color(0xFF2A1F0A).withValues(alpha: 0.55),
            Colors.transparent,
          ]));
    final a = t * 2 * math.pi;
    void ribbon(double y0, double amp, double phase, double width, List<Color> colors, double shift) {
      final dx = math.sin(a + phase) * 24;
      final path = Path()
        ..moveTo(-60 + dx, h * y0 + math.sin(a + phase + 1) * amp)
        ..cubicTo(w * 0.25 + dx, h * (y0 - 0.22) + math.sin(a * 1 + phase) * amp, w * 0.55 - dx, h * (y0 + 0.30) + math.cos(a + phase) * amp,
            w + 60 + dx, h * (y0 - 0.12 + shift) + math.sin(a + phase + 2) * amp);
      for (var i = 0; i < 3; i++) {
        final grow = 1 + i * 1.8;
        final paint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width * grow
          ..shader = ui.Gradient.linear(Offset(0, h * y0), Offset(w, h * (y0 - 0.1)), [
            colors[0].withValues(alpha: 0.0),
            colors[1].withValues(alpha: i == 0 ? 0.9 : 0.12),
            colors[2].withValues(alpha: i == 0 ? 0.8 : 0.10),
            colors[0].withValues(alpha: 0.0),
          ], const [0.0, 0.3, 0.7, 1.0]);
        canvas.drawPath(path, paint);
      }
    }

    const gold = [Color(0xFF8A5A00), Color(0xFFFFB81F), Color(0xFFFFE08A)];
    const amber = [Color(0xFF4A2A00), Color(0xFFE08A00), Color(0xFFFFC94D)];
    const silver = [Color(0xFF30343A), Color(0xFFB8BEC8), Color(0xFFF4F6F8)];
    ribbon(0.18, 20, 0.0, 5, gold, 0.30);
    ribbon(0.30, 26, 1.4, 14, amber, -0.1);
    ribbon(0.56, 22, 2.6, 4, silver, 0.1);
    ribbon(0.66, 30, 3.8, 18, gold, -0.2);
    ribbon(0.86, 18, 5.0, 6, amber, -0.35);
    // قاعدة داكنة تحت البطاقة لقراءة أوضح.
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, h * 0.55), Offset(0, h), [Colors.transparent, const Color(0xFF07080A).withValues(alpha: 0.7)]));
  }

  @override
  bool shouldRepaint(GoldRibbonPainter old) => old.t != t;
}
