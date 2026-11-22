import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/numfmt.dart';
import '../../data/settings.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// شاشة المزيد (7.8): أقسام متتالية، كل قسم في بطاقة واحدة بفواصل رفيعة.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final p = context.palette;

    return ListView(
      padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
      children: [
        _Section(
          title: 'الأدوات',
          children: [
            _tile(context, Icons.calculate_outlined, 'حاسبة الزكاة', () => context.push('/zakat')),
            _tile(context, Icons.diamond_outlined, 'حاسبة المشغولات', () => context.push('/jewelry')),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          title: 'المظهر',
          children: [
            for (final (mode, label) in [
              (MizanThemeMode.dark, 'غامق'),
              (MizanThemeMode.light, 'فاتح'),
              (MizanThemeMode.system, 'تابع النظام'),
            ])
              ListTile(
                title: Text(label, style: TextStyle(color: p.text)),
                trailing: settings.themeMode == mode
                    ? Icon(Icons.check, color: p.gold) // علامة ✓ لا تنعكس في RTL (5.8)
                    : null,
                onTap: () => ref.read(settingsProvider.notifier).setThemeMode(mode),
              ),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          title: 'الأرقام',
          children: [
            for (final (n, label) in [
              (MizanNumerals.latn, 'غربية 123'),
              (MizanNumerals.arab, 'عربية ١٢٣'),
            ])
              ListTile(
                title: Text(label, style: TextStyle(color: p.text)),
                trailing: settings.numerals == n ? Icon(Icons.check, color: p.gold) : null,
                onTap: () => ref.read(settingsProvider.notifier).setNumerals(n),
              ),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          title: 'الحساب',
          children: [
            _tile(context, Icons.login, 'تسجيل الدخول', () => context.push('/login')),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          title: 'القانونية',
          children: [
            _tile(context, Icons.privacy_tip_outlined, 'سياسة الخصوصية', () => context.push('/legal/privacy')),
            _tile(context, Icons.description_outlined, 'شروط الاستخدام', () => context.push('/legal/terms')),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          title: 'عن التطبيق',
          children: [
            ListTile(
              title: Text('ميزان', style: TextStyle(color: p.text)),
              subtitle: Text('نسخة تطوير 0.1 — الأسعار الحالية بيانات تجريبية موسومة',
                  style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    final p = context.palette;
    return ListTile(
      leading: Icon(icon, color: p.gold, size: 20),
      title: Text(label, style: TextStyle(color: p.text)),
      trailing: Icon(Icons.chevron_left, color: p.faint, size: 20),
      onTap: onTap,
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x2, vertical: MizanSpacing.x1),
          child: Text(title, style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
        ),
        Card(
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Divider(color: p.hairline, height: 1),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}
