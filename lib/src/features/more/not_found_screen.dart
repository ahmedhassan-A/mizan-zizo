import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// 404 عربية هادئة بنفس نظام التصميم (7.13).
class NotFoundScreen extends StatelessWidget {
  const NotFoundScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('الصفحة دي مش موجودة', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: MizanSpacing.x3),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: const Color(0xFF17140E)),
              onPressed: () => context.go('/'),
              child: const Text('ارجع للرئيسية'),
            ),
          ],
        ),
      ),
    );
  }
}
