import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/strings_ext.dart';
import '../core/ui_lang.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// القائمة الجانبية (همبرجر): كل مزايا التطبيق في مكان واحد، مجمّعة بعناوين هادئة
/// على نسق الشريط الجانبي في مرجع Ember. لا ميزة هنا غير موجودة فعلًا في التطبيق.
class MizanDrawer extends StatelessWidget {
  const MizanDrawer({super.key, required this.currentTab, required this.onTab, this.showAdmin = false, this.unreadAlerts = 0});

  /// فهرس التبويب الحالي (0 إلى 4).
  final int currentTab;
  final void Function(int index) onTab;
  final bool showAdmin;

  /// عدد التنبيهات غير المقروءة، يظهر كعدّاد هادئ بجانب بند «التنبيهات» (نسق عددات مرجع Ember).
  final int unreadAlerts;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final t = context.t;
    void tab(int i) {
      Navigator.of(context).pop();
      onTab(i);
    }

    void open(String path) {
      Navigator.of(context).pop();
      context.push(path);
    }

    Widget header(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(MizanSpacing.x4, MizanSpacing.x4, MizanSpacing.x4, MizanSpacing.x1),
          child: Text(t, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
        );

    Widget item(IconData icon, String label, VoidCallback onTap, {bool selected = false, Key? key, int count = 0}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x2),
          child: ListTile(
            key: key,
            dense: true,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            selected: selected,
            selectedTileColor: p.surface2,
            leading: Icon(icon, size: 20, color: selected ? p.gold : p.muted),
            title: Text(label, style: TextStyle(color: selected ? p.text : p.muted, fontSize: MizanType.s14)),
            // عدّاد بند هادئ كما في المرجع: رقم صغير باهت عند الطرف، والعدد الفعلي لقارئ الشاشة.
            trailing: count > 0
                ? Semantics(
                    label: tr('$count غير مقروء', '$count unread'),
                    child: ExcludeSemantics(
                      child: Text(count > 99 ? '99+' : '$count', style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
                    ),
                  )
                : null,
            onTap: onTap,
          ),
        );

    return Drawer(
      key: const Key('mizan-drawer'),
      backgroundColor: p.bg,
      shape: const RoundedRectangleBorder(),
      child: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Text(t.drawerBrand, style: TextStyle(color: p.gold, fontSize: MizanType.s20, fontWeight: FontWeight.w600)),
            ),
            header(t.drawerNav),
            item(Icons.home_outlined, t.tabHome, () => tab(0), selected: currentTab == 0, key: const Key('drawer-home')),
            item(Icons.show_chart, t.tabPrices, () => tab(1), selected: currentTab == 1, key: const Key('drawer-prices')),
            item(Icons.account_balance_wallet_outlined, t.tabWallet, () => tab(2), selected: currentTab == 2, key: const Key('drawer-wallet')),
            item(Icons.notifications_none, t.tabAlerts, () => tab(3), selected: currentTab == 3, key: const Key('drawer-alerts'), count: unreadAlerts),
            header(t.drawerTools),
            item(Icons.currency_exchange, t.convTitle, () => open('/converter'), key: const Key('drawer-converter')),
            item(Icons.calculate_outlined, t.zakatCalc, () => open('/zakat'), key: const Key('drawer-zakat')),
            item(Icons.diamond_outlined, t.jewelryCalc, () => open('/jewelry'), key: const Key('drawer-jewelry')),
            item(Icons.compare_arrows, t.compareDates, () => open('/compare'), key: const Key('drawer-compare')),
            header(t.drawerApp),
            item(Icons.settings_outlined, t.settings, () => open('/settings'), key: const Key('drawer-settings')),
            if (showAdmin) item(Icons.admin_panel_settings_outlined, t.ownerPanel, () => open('/admin'), key: const Key('drawer-admin')),
            item(Icons.privacy_tip_outlined, t.privacyPolicy, () => open('/legal/privacy'), key: const Key('drawer-privacy')),
            item(Icons.description_outlined, t.terms, () => open('/legal/terms'), key: const Key('drawer-terms')),
          ],
        ),
      ),
    );
  }
}
