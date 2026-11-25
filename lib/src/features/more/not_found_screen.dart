import 'package:go_router/go_router.dart';
import '../../core/ui_lang.dart';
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
            Text(tr('الصفحة دي مش موجودة', 'This page does not exist'), style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: MizanSpacing.x3),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: p.gold, foregroundColor: p.onGold),
              onPressed: () => context.go('/'),
              child: Text(tr('ارجع للرئيسية', 'Back to home')),
            ),
          ],
        ),
      ),
    );
  }
}
