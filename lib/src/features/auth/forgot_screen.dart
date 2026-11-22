import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// استرجاع كلمة السر (7.11): بلا مزود بريد مهيأ — رسالة صادقة، لا نموذج ميت.
class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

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
            Card(
              child: Padding(
                padding: const EdgeInsets.all(MizanSpacing.x4),
                child: Text(
                  'الاسترجاع بالبريد مش مفعل حاليًّا لأن خدمة البريد لسه متجهزتش. أول ما الحسابات تشتغل هتقدر تسترجع من هنا.',
                  style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.7),
                ),
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
            TextButton(onPressed: () => context.go('/login'), child: const Text('ارجع لتسجيل الدخول')),
          ],
        ),
      ),
    );
  }
}
