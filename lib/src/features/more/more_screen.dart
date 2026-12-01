import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../theme/tilt_switch.dart';
import '../../core/ui_lang.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/strings_ext.dart';
import '../../core/assets/catalog.dart';
import '../../core/contact.dart';
import '../../core/format/numfmt.dart';
import '../../data/ad_consent.dart';
import '../../data/lock_state.dart';
import '../../data/settings.dart';
import '../home/ingot_illustration.dart';
import '../widgets/mizan_segmented.dart';
import '../widgets/mizan_widgets.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../admin/admin_status_screen.dart';
import 'account_panel.dart';
import 'backup_panel.dart';
import 'push_panel.dart';
import '../../data/push_service.dart';
import '../../data/banner_ad.dart';

/// شاشة المزيد (7.8): أقسام متتالية، كل قسم في بطاقة واحدة بفواصل رفيعة.
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key, this.settingsOnly = false});

  /// عرض «الإعدادات» من القائمة الجانبية: نفس أقسام الإعدادات بلا قسم الأدوات.
  final bool settingsOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final p = context.palette;

    return ListView(
      padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
      children: [
        if (!settingsOnly) ...[
        _Section(
          title: context.t.drawerTools,
          children: [
            _tile(context, Icons.calculate_outlined, context.t.zakatCalc, () => context.push('/zakat'), asset: 'crescent'),
            _tile(context, Icons.diamond_outlined, context.t.jewelryCalc, () => context.push('/jewelry')),
            _tile(context, Icons.compare_arrows, context.t.compareDates, () => context.push('/compare'), asset: 'scale'),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        ],
        _Section(
          key: const Key('language-section'),
          title: context.t.langSection,
          children: [
            for (final (lang, label) in [
              (MizanLanguage.ar, context.t.langArabic),
              (MizanLanguage.en, context.t.langEnglish),
              (MizanLanguage.system, context.t.langSystem),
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
          title: context.t.secAppearance,
          children: [
            for (final (mode, label) in [
              (MizanThemeMode.dark, context.t.themeDark),
              (MizanThemeMode.light, context.t.themeLight),
              (MizanThemeMode.system, context.t.themeSystem),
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
          title: context.t.secNumerals,
          children: [
            for (final (n, label) in [
              (MizanNumerals.latn, context.t.numWestern),
              (MizanNumerals.arab, context.t.numArabic),
            ])
              ListTile(
                title: Text(label, style: TextStyle(color: p.text)),
                trailing: settings.numerals == n ? Icon(Icons.check, color: p.gold) : null,
                onTap: () => ref.read(settingsProvider.notifier).setNumerals(n),
              ),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(title: context.t.secFavorites, children: const [FavoriteAssetsPanel()]),
        const SizedBox(height: MizanSpacing.x3),
        _Section(title: context.t.secAccount, children: const [AccountPanel()]),
        const SizedBox(height: MizanSpacing.x3),
        _Section(title: context.t.secBackup, children: const [BackupPanel()]),
        if (ref.watch(pushGatewayProvider) != null) ...[
          const SizedBox(height: MizanSpacing.x3),
          _Section(title: context.t.secNotifications, children: const [PushPanel()]),
        ],
        const SizedBox(height: MizanSpacing.x3),
        const _LockSection(),
        if (ref.watch(adminAccessProvider))
          ListTile(
            key: const Key('admin-entry'),
            leading: Mizan3dIcon(
              name: 'gear',
              size: 28,
              fallback: Icon(Icons.admin_panel_settings_outlined, color: context.palette.gold, size: 20),
              scaledFallback: Icon(Icons.admin_panel_settings_outlined, color: context.palette.gold, size: 20),
            ),
            title: Text(context.t.ownerPanel, style: TextStyle(color: context.palette.text)),
            onTap: () => context.push('/admin'),
          ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          title: context.t.secLegal,
          children: [
            _tile(context, Icons.privacy_tip_outlined, context.t.privacyPolicy, () => context.push('/legal/privacy')),
            _tile(context, Icons.description_outlined, context.t.terms, () => context.push('/legal/terms')),
            if (ref.watch(adConsentProvider).privacyOptionsRequired)
              ListTile(
                key: const Key('ad-privacy-entry'),
                leading: Icon(Icons.ads_click_outlined, color: p.gold, size: 20),
                title: Text(tr('خيارات الخصوصية للإعلانات', 'Ad privacy options'), style: TextStyle(color: p.text)),
                onTap: () => ref.read(adConsentProvider.notifier).showPrivacyOptions(),
              ),
          ],
        ),
        const SizedBox(height: MizanSpacing.x3),
        _Section(
          title: context.t.secAbout,
          children: [
            ListTile(
              title: Text(context.t.drawerBrand, style: TextStyle(color: p.text)),
              subtitle: Text(context.t.aboutVersion,
                  style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
            ),
            ListTile(
              key: const Key('contact-us-tile'),
              leading: Icon(Icons.mail_outline, color: p.gold, size: 20),
              title: Text(tr('تواصل معنا', 'Contact us'), style: TextStyle(color: p.text)),
              subtitle: Text(kSupportEmail, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
              trailing: Icon(UiLang.chevron, color: p.faint, size: 20),
              onTap: () => openSupportEmail(context),
            ),
          ],
        ),
        const SlimBanner(),
      ],
    );
  }

  Widget _tile(BuildContext context, IconData icon, String label, VoidCallback onTap, {String? asset}) {
    final p = context.palette;
    final plain = Icon(icon, color: p.gold, size: 20);
    return ListTile(
      leading: asset == null ? plain : Mizan3dIcon(name: asset, size: 28, fallback: plain, scaledFallback: plain),
      title: Text(label, style: TextStyle(color: p.text)),
      trailing: Icon(UiLang.chevron, color: p.faint, size: 20),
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
      // Removing the lock needs the current PIN, so a borrowed unlocked phone cannot switch it off.
      // verifyPin shares the lockout counter with the lock screen, so this is not a way to guess the PIN.
      final ok = await showDialog<bool>(context: context, builder: (_) => const DisableLockDialog()) ?? false;
      if (ok) await ref.read(lockProvider.notifier).disable();
    }
  }

  /// ورقة تعيين الرقم السري: إدخال مرتين + تحذير «لا استعادة محلية» (19.5).
  Future<String?> _showSetPinSheet(BuildContext context) async {
    final p = context.palette;
    final first = TextEditingController();
    final second = TextEditingController();
    String? error;
    final result = await showModalBottomSheet<String>(
    useRootNavigator: true,
    useSafeArea: true,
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
              Text(context.t.setPin, style: TextStyle(color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
              const SizedBox(height: MizanSpacing.x2),
              // تحذير واضح وقت التفعيل (19.5): لو نسيت الرقم، القفل بيتعاد ضبطه بالكامل.
              Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: p.down, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      context.t.pinNoRecovery,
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
                decoration: InputDecoration(counterText: '', labelText: context.t.pinLabel),
              ),
              TextField(
                controller: second,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 8,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(counterText: '', labelText: context.t.pinConfirm, errorText: error),
              ),
              const SizedBox(height: MizanSpacing.x3),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final a = first.text.trim();
                    final b = second.text.trim();
                    if (a.length < 4) {
                      setSheetState(() => error = context.t.pinTooShort);
                      return;
                    }
                    if (a != b) {
                      setSheetState(() => error = context.t.pinMismatch);
                      return;
                    }
                    Navigator.of(sheetContext).pop(a);
                  },
                  child: Text(context.t.enableLock),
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
      title: context.t.secLockPrivacy,
      children: [
        SwitchListTile(
          title: Text(context.t.lockApp, style: TextStyle(color: p.text)),
          subtitle: Text(
            lock.enabled ? context.t.lockOn : context.t.lockOff,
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
                Text(context.t.lockTimeout, style: TextStyle(color: p.text)),
                const SizedBox(height: MizanSpacing.x2),
                SizedBox(
                  width: double.infinity,
                  child: MizanSegmented<LockTimeout>(
                    options: LockTimeout.values,
                    labels: [for (final t in LockTimeout.values) t.label],
                    selected: lock.timeout,
                    onChanged: (v) => ref.read(lockProvider.notifier).setTimeout(v),
                  ),
                ),
              ],
            ),
          ),
        SwitchListTile(
          title: Text(context.t.hideSensitive, style: TextStyle(color: p.text)),
          subtitle: Text(context.t.hideSensitiveSub,
              style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
          value: settings.hideAmounts,
          onChanged: (v) => ref.read(settingsProvider.notifier).setHideAmounts(v),
        ),
        const TiltSwitchTile(),
        SwitchListTile(
          title: Text(context.t.weeklySummary, style: TextStyle(color: p.text)),
          subtitle: Text(context.t.weeklySummarySub,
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
        MizanCard(
          margin: const EdgeInsets.all(4),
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
              label: Text(a.label),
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
        Text(context.t.favKarats, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
        const SizedBox(height: MizanSpacing.x2),
        _chips(context, ref, settings, (a) => a.kind != AssetKind.currency),
        const SizedBox(height: MizanSpacing.x3),
        Text(context.t.favCurrencies, style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
        const SizedBox(height: MizanSpacing.x2),
        _chips(context, ref, settings, (a) => a.kind == AssetKind.currency),
        const SizedBox(height: MizanSpacing.x3),
        Text(context.t.favNote,
            style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
      ]),
    );
  }
}

/// Asks for the current PIN before the app lock is turned off. Pops true only after the PIN is verified.
class DisableLockDialog extends ConsumerStatefulWidget {
  const DisableLockDialog({super.key});

  @override
  ConsumerState<DisableLockDialog> createState() => _DisableLockDialogState();
}

class _DisableLockDialogState extends ConsumerState<DisableLockDialog> {
  final _pin = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pin = _pin.text.trim();
    if (pin.length < 4) {
      setState(() => _error = tr('الرقم السري 4 أرقام على الأقل', 'The PIN must be at least 4 digits'));
      return;
    }
    setState(() => _busy = true);
    final ok = await ref.read(lockProvider.notifier).verifyPin(pin);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    final lockedOut = ref.read(lockProvider).isLockedOut;
    setState(() {
      _busy = false;
      _pin.clear();
      _error = lockedOut
          ? tr('محاولات كتير غلط. استنى شوية وجرّب تاني.', 'Too many wrong tries. Wait a bit and try again.')
          : tr('الرقم السري غلط', 'Wrong PIN');
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('وقف القفل', 'Turn the lock off')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('اكتب الرقم السري الحالي علشان توقف القفل.', 'Enter the current PIN to turn the lock off.')),
          TextField(
            key: const Key('disable-lock-pin'),
            controller: _pin,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 8,
            autofocus: true,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              counterText: '',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _busy ? null : _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(tr('إلغاء', 'Cancel')),
        ),
        TextButton(
          key: const Key('disable-lock-confirm'),
          onPressed: _busy ? null : _submit,
          child: Text(tr('وقف القفل', 'Turn off')),
        ),
      ],
    );
  }
}
