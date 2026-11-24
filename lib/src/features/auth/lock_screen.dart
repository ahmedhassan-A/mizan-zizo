import 'dart:async';
import '../../core/ui_lang.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/lock_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// شاشة قفل التطبيق (19.5): هادئة وبسيطة — شعار، زر بصمة كبير (إن توفّر)،
/// حقل رقم سري، وسطر صدق يوضح أن القفل حماية عرض محلية لا تشفير.
/// تظهر كبوّابة فوق التطبيق كله عند isLocked، وتغطي الأرقام خلفها تمامًا.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _pinController = TextEditingController();
  final _auth = LocalAuthentication();
  bool _biometricsAvailable = false;
  bool _showForgotInfo = false;
  String? _error;
  Timer? _lockoutTicker;

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
    _lockoutTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(lockProvider).isLockedOut) {
        setState(() {}); // تحديث عدّاد الحظر المؤقت
        if (!ref.read(lockProvider).isLockedOut) setState(() {});
      }
    });
  }

  Future<void> _checkBiometrics() async {
    try {
      final can = await _auth.canCheckBiometrics;
      final supported = await _auth.isDeviceSupported();
      if (mounted) setState(() => _biometricsAvailable = can || supported);
    } catch (_) {
      // MissingPluginException في الاختبارات/المنصات غير المدعومة = بلا بصمة (19.5: رقم سري فقط).
      if (mounted) setState(() => _biometricsAvailable = false);
    }
  }

  Future<void> _tryBiometrics() async {
    setState(() => _error = null);
    try {
      final ok = await _auth.authenticate(
        localizedReason: tr('افتح ميزان ببصمتك', 'Unlock Mizan with your biometrics'),
        biometricOnly: true,
      );
      if (ok) {
        await ref.read(lockProvider.notifier).unlockWithBiometrics();
      }
    } on PlatformException catch (e) {
      // عدم تهيئة البصمة على أندرويد يُوجَّه لإعدادات النظام (19.5).
      if (!mounted) return;
      setState(() => _error = e.code == 'NotEnrolled'
          ? tr('مفيش بصمة متسجلة على الجهاز. سجّلها من إعدادات النظام الأول.', 'No biometrics enrolled on this device. Enrol them in system settings first.')
          : tr('البصمة مش متاحة دلوقتي. جرّب الرقم السري.', 'Biometrics unavailable right now. Try the PIN.'));
    }
  }

  Future<void> _submitPin() async {
    final pin = _pinController.text.trim();
    if (pin.length < 4) {
      setState(() => _error = tr('الرقم السري 4 أرقام على الأقل', 'The PIN must be at least 4 digits'));
      return;
    }
    final ok = await ref.read(lockProvider.notifier).verifyPin(pin);
    if (!mounted) return;
    _pinController.clear();
    if (!ok && !ref.read(lockProvider).isLockedOut) {
      setState(() => _error = tr('الرقم السري غلط', 'Wrong PIN'));
    } else {
      setState(() => _error = null);
    }
  }

  @override
  void dispose() {
    _lockoutTicker?.cancel();
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lock = ref.watch(lockProvider);
    final lockedOut = lock.isLockedOut;
    final remaining = lock.lockoutRemaining;

    return PopScope(
      canPop: false, // القفل بوّابة كاملة: زر الرجوع لا يتجاوزه (19.5).
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(MizanSpacing.x6),
            child: Column(
              children: [
                const Spacer(),
                Icon(Icons.lock_outline, size: 56, color: p.gold),
                const SizedBox(height: MizanSpacing.x4),
                Text(tr('ميزان مقفول', 'Mizan is locked'), style: TextStyle(color: p.text, fontSize: MizanType.s20, fontWeight: FontWeight.w600)),
                const SizedBox(height: MizanSpacing.x6),
                if (lockedOut) ...[
                  Icon(Icons.timer_outlined, color: p.down, size: 32),
                  const SizedBox(height: MizanSpacing.x2),
                  Text(
                    tr('محاولات كتير غلط. استنى ${remaining.inMinutes > 0 ? '${remaining.inMinutes + 1} دقيقة' : '${remaining.inSeconds + 1} ثانية'} وجرب تاني', 'Too many wrong attempts. Wait ${remaining.inMinutes > 0 ? '${remaining.inMinutes + 1} minutes' : '${remaining.inSeconds + 1} seconds'} and try again'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.down, fontSize: MizanType.s14),
                  ),
                ] else ...[
                  if (_biometricsAvailable) ...[
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: p.onGold),
                        onPressed: _tryBiometrics,
                        icon: const Icon(Icons.fingerprint, size: 28),
                        label: Text(tr('افتح بالبصمة', 'Unlock with biometrics'), style: TextStyle(fontSize: MizanType.s16)),
                      ),
                    ),
                    const SizedBox(height: MizanSpacing.x4),
                    Text(tr('أو', 'or'), style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                    const SizedBox(height: MizanSpacing.x4),
                  ],
                  TextField(
                    controller: _pinController,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    maxLength: 8,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: MizanType.s20, letterSpacing: 8, fontFeatures: [FontFeature.tabularFigures()]),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: tr('الرقم السري', 'PIN'),
                      hintStyle: TextStyle(color: p.faint, letterSpacing: 0),
                      errorText: _error,
                    ),
                    onSubmitted: (_) => _submitPin(),
                  ),
                  const SizedBox(height: MizanSpacing.x2),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _submitPin,
                      child: Text(tr('افتح بالرقم السري', 'Unlock with PIN')),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _showForgotInfo = !_showForgotInfo),
                    child: Text(tr('نسيت الرقم السري؟', 'Forgot your PIN?'), style: TextStyle(color: p.muted)),
                  ),
                  // «نسيت الرقم» يشرح بصدق بلا أي مسح غير مشروط للقفل (19.5):
                  // الاسترجاع الحقيقي ينتظر تسجيل الدخول الفعلي غير المتاح بعد.
                  if (_showForgotInfo)
                    Container(
                      padding: const EdgeInsets.all(MizanSpacing.x3),
                      decoration: BoxDecoration(
                        color: p.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, size: 16, color: p.muted),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tr('مفيش استعادة محلية للرقم السري. استرجاع القفل بيتطلب تسجيل دخول بحسابك، وده لسه مش متاح في النسخة دي. القفل هيفضل شغال لحماية بياناتك.', 'There is no local PIN recovery. Recovering the lock requires signing in with your account, which is not available in this version yet. The lock stays on to protect your data.'),
                              style: TextStyle(color: p.muted, fontSize: MizanType.s12),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                const Spacer(),
                // سطر الصدق (19.5): القفل حماية عرض، ليس تشفيرًا.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.info_outline, size: 14, color: p.faint),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        tr('القفل حماية عرض على جهازك بس، مش بديل عن تشفير البيانات وأمان حسابك', 'The lock only protects what is shown on your device. It does not replace data encryption or your account security'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.faint, fontSize: MizanType.s12),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
