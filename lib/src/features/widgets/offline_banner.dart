import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../l10n/strings_ext.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/pricing_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// شريط عدم الاتصال (13.x): يظهر عند فشل جلب الأسعار ويُبقي آخر قيم معروضة في الشاشات.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(freshBoardProvider).hasError;
    if (!offline) return const SizedBox.shrink();
    final p = context.palette;
    return Material(
      color: p.surface2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x4, vertical: MizanSpacing.x1),
        child: Row(
          children: [
            Icon(Icons.wifi_off, size: 16, color: p.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(context.t.offlineBanner,
                  style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
            ),
            TextButton(
              onPressed: () => ref.invalidate(priceBoardProvider),
              child: Text(context.t.retry),
            ),
          ],
        ),
      ),
    );
  }
}
