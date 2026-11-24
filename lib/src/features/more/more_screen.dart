import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../data/lock_state.dart';
import '../../data/settings.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../admin/admin_status_screen.dart';
import 'account_panel.dart';
import 'backup_panel.dart';
import 'push_panel.dart';
import '../../data/push_service.dart';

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
            _tile(context, Icons.compare_arrows, 'قارن بين تاريخين', () => context.push('/compare')),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          key: const Key('language-section'),
          title: AppStrings.of(context).langSection,
          children: [
            for (final (lang, label) in [
              (MizanLanguage.ar, AppStrings.of(context).langArabic),
              (MizanLanguage.en, AppStrings.of(context).langEnglish),
              (MizanLanguage.system, AppStrings.of(context).langSystem),
            ])
              ListTile(
                key: Key('language-${lang.name}'),
                title: Text(label, style: TextStyle(color: p.text)),
                trailing: settings.language == lang ? Icon(Icons.check, color: p.gold) : null,
                onTap: () => ref.read(settingsProvider.notifier).setLanguage(lang),
              ),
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
        const _Section(title: 'المفضلة في الرئيسية', children: [FavoriteAssetsPanel()]),
        const SizedBox(height: MizanSpacing.x3),
        const _Section(title: 'الحساب', children: [AccountPanel()]),
        const SizedBox(height: MizanSpacing.x3),
        const _Section(title: 'النسخ الاحتياطي', children: [BackupPanel()]),
        if (ref.watch(pushGatewayProvider) != null) ...[
          const SizedBox(height: MizanSpacing.x3),
          const _Section(title: 'الإشعارات', children: [PushPanel()]),
        ],
        const SizedBox(height: MizanSpacing.x3),
        const _LockSection(),
        if (ref.watch(adminAccessProvider))
          ListTile(
            key: const Key('admin-entry'),
            leading: Icon(Icons.admin_panel_settings_outlined, color: context.palette.gold, size: 20),
            title: Text('لوحة المالك', style: TextStyle(color: context.palette.text)),
            onTap: () => context.push('/admin'),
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

/// قسم القفل والخصوصية (19.5): مفعّل اختياري (خاملة افتراضيًّا)، مهلة،
/// و«إخفاء الأرقام الحساسة» مستقل لا يحتاج تفعيل القفل.
class _LockSection extends ConsumerWidget {
  const _LockSection();

  Future<void> _onLockToggle(BuildContext context, WidgetRef ref, bool turningOn) async {
    if (turningOn) {
      final pin = await _showSetPinSheet(context);
      if (pin != null) {
        await ref.read(lockProvider.notifier).setPinAndEnable(pin);
      }
    } else {
      await ref.read(lockProvider.notifier).disable();
    }
  }

  /// ورقة تعيين الرقم السري: إدخال مرتين + تحذير «لا استعادة محلية» (19.5).
  Future<String?> _showSetPinSheet(BuildContext context) async {
    final p = context.palette;
    final first = TextEditingController();
    final second = TextEditingController();
    String? error;
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: MizanSpacing.x4,
            right: MizanSpacing.x4,
            top: MizanSpacing.x4,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + MizanSpacing.x4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('عيّن رقم سري', style: TextStyle(color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
              const SizedBox(height: MizanSpacing.x2),
              // تحذير واضح وقت التفعيل (19.5): لو نسيت الرقم، القفل بيتعاد ضبطه بالكامل.
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.down, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'لو نسيت الرقم السري مفيش استعادة محلية — هتحتاج تعيد تسجيل الدخول وضبط القفل من الأول',
                      style: TextStyle(color: p.down, fontSize: MizanType.s12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: MizanSpacing.x3),
              TextField(
                controller: first,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 8,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(counterText: '', labelText: 'الرقم السري (4 أرقام على الأقل)'),
              ),
              TextField(
                controller: second,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 8,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(counterText: '', labelText: 'أكد الرقم السري', errorText: error),
              ),
              const SizedBox(height: MizanSpacing.x3),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final a = first.text.trim();
                    final b = second.text.trim();
                    if (a.length < 4) {
                      setSheetState(() => error = 'الرقم السري 4 أرقام على الأقل');
                      return;
                    }
                    if (a != b) {
                      setSheetState(() => error = 'الرقمان مش متطابقين');
                      return;
                    }
                    Navigator.of(sheetContext).pop(a);
                  },
                  child: const Text('فعّل القفل'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return result;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final lock = ref.watch(lockProvider);
    final settings = ref.watch(settingsProvider);
    return _Section(
      title: 'القفل والخصوصية',
      children: [
        SwitchListTile(
          title: Text('قفل التطبيق', style: TextStyle(color: p.text)),
          subtitle: Text(
            lock.enabled ? 'مفعّل — حماية عرض محلية مش تشفير' : 'خامل — الرقم السري بيتحفظ مشتقًا مش نصًا صريحًا',
            style: TextStyle(color: p.faint, fontSize: MizanType.s12),
          ),
          value: lock.enabled,
          onChanged: (v) => _onLockToggle(context, ref, v),
        ),
        if (lock.enabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(
                MizanSpacing.x4, MizanSpacing.x2, MizanSpacing.x4, MizanSpacing.x3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('مهلة القفل', style: TextStyle(color: p.text)),
                const SizedBox(height: MizanSpacing.x2),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<LockTimeout>(
                    segments: [
                      for (final t in LockTimeout.values)
                        ButtonSegment(value: t, label: Text(t.labelAr, style: const TextStyle(fontSize: MizanType.s12))),
                    ],
                    selected: {lock.timeout},
                    onSelectionChanged: (s) => ref.read(lockProvider.notifier).setTimeout(s.first),
                  ),
                ),
              ],
            ),
          ),
        SwitchListTile(
          title: Text('إخفاء الأرقام الحساسة', style: TextStyle(color: p.text)),
          subtitle: Text('يستبدل المبالغ بنقاط في المحفظة والزكاة لحد ما تطفيها',
              style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          value: settings.hideAmounts,
          onChanged: (v) => ref.read(settingsProvider.notifier).setHideAmounts(v),
        ),
        SwitchListTile(
          title: Text('ملخص أسبوعي في المحفظة', style: TextStyle(color: p.text)),
          subtitle: Text('بطاقة جوه التطبيق بس، مفيش إشعارات. مطفية لحد ما تفعّلها',
              style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          value: settings.weeklySummary,
          onChanged: (v) => ref.read(settingsProvider.notifier).setWeeklySummary(v),
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({super.key, required this.title, required this.children});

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

/// اختيار الأصول اللي تظهر في بطاقة الرئيسية (7.8 بند 5): رقائق بحالة مختارة ذهبية.
class FavoriteAssetsPanel extends ConsumerWidget {
  const FavoriteAssetsPanel({super.key});

  Widget _chips(BuildContext context, WidgetRef ref, SettingsState settings, bool Function(AssetDef) test) {
    final p = context.palette;
    return Wrap(
        spacing: MizanSpacing.x2,
        runSpacing: MizanSpacing.x2,
        children: [
          for (final a in kAssets.where(test))
            FilterChip(
              key: Key('fav-${a.code}'),
              label: Text(a.nameAr),
              selected: settings.homeAssets.contains(a.code),
              selectedColor: p.gold.withValues(alpha: 0.18),
              checkmarkColor: p.gold,
              side: BorderSide(color: settings.homeAssets.contains(a.code) ? p.gold : p.hairline),
              labelStyle: TextStyle(color: settings.homeAssets.contains(a.code) ? p.gold : p.text),
              onSelected: (_) => ref.read(settingsProvider.notifier).toggleHomeAsset(a.code),
            ),
        ],
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final settings = ref.watch(settingsProvider);
    return Padding(
      padding: const EdgeInsets.all(MizanSpacing.x4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('العيارات والمعادن', style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
        const SizedBox(height: MizanSpacing.x2),
        _chips(context, ref, settings, (a) => a.kind != AssetKind.currency),
        const SizedBox(height: MizanSpacing.x3),
        Text('العملات', style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
        const SizedBox(height: MizanSpacing.x2),
        _chips(context, ref, settings, (a) => a.kind == AssetKind.currency),
        const SizedBox(height: MizanSpacing.x3),
        Text('بتتحكم في اللي يظهر في بطاقة الرئيسية بس. الأسعار كلها بالجنيه المصري.',
            style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
      ]),
    );
  }
}
