import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'nav/mizan_transitions.dart';

import 'package:material_ui/material_ui.dart';

import 'data/alerts_providers.dart';
import 'data/auth_state.dart';
import 'data/lock_state.dart';
import 'data/pricing_service.dart';
import 'data/settings.dart';
import 'data/sync_providers.dart';
import 'features/admin/admin_status_screen.dart';
import 'features/alerts/alerts_screen.dart';
import 'features/auth/lock_screen.dart';
import 'features/compare/compare_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';
import 'features/intro/launch_intro.dart';
import 'theme/tilt.dart';
import 'features/jewelry/jewelry_screen.dart';
import 'features/auth/forgot_screen.dart';
import 'features/widgets/account_menu_button.dart';
import 'features/widgets/offline_banner.dart';
import 'features/legal/legal_screen.dart';
import 'features/more/more_screen.dart';
import 'features/more/not_found_screen.dart';
import 'features/prices/asset_screen.dart';
import 'features/prices/prices_screen.dart';
import 'features/wallet/wallet_screen.dart';
import 'features/zakat/zakat_screen.dart';
import 'features/more/sync_conflicts_screen.dart';
import 'features/auth/reset_password_screen.dart';
import 'core/ui_lang.dart';
import 'nav/wave_nav.dart';
import '../l10n/strings_ext.dart';
import 'nav/mizan_drawer.dart';
import 'features/converter/converter_screen.dart';
import 'theme/app_theme.dart';
import 'features/widgets/mizan_widgets.dart';

/// التطبيق: RTL عربي بالكامل (5.8) مع الثيم الغامق افتراضيًّا.
class MizanApp extends ConsumerStatefulWidget {
  const MizanApp({super.key});

  @override
  ConsumerState<MizanApp> createState() => _MizanAppState();
}

class _MizanAppState extends ConsumerState<MizanApp>
    with WidgetsBindingObserver {
  DateTime? _backgroundedAt;
  bool _introShowing = true;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (ref.read(freshnessTickerEnabledProvider)) {
      ref.read(freshnessClockProvider.notifier).startTicker();
    }
    // مزامنة عند فتح التطبيق لو فيه حساب مسجل (الضيف: لا شيء).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(syncProvider.notifier).syncNow());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// دورة الحياة (19.5): نسجّل وقت الخلفية، وعند العودة نطبّق مهلة القفل.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.inactive:
        _backgroundedAt ??= DateTime.now();
      case AppLifecycleState.resumed:
        final away = _backgroundedAt == null
            ? Duration.zero
            : DateTime.now().difference(_backgroundedAt!);
        _backgroundedAt = null;
        ref.read(freshnessClockProvider.notifier).touch();
        ref.read(lockProvider.notifier).onResumedAfterBackground(away);
        unawaited(ref.read(syncProvider.notifier).syncNow());
      case AppLifecycleState.detached:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(_routerProvider);
    final locked = ref.watch(lockProvider.select((l) => l.isLocked));
    // يُبقي سلك تقييم التنبيهات حيًّا طوال عمر التطبيق (11.2).
    ref.watch(alertEvaluationProvider);
    ref.listen(passwordRecoveryProvider, (_, next) {
      if (next is AsyncData) router.go('/reset-password');
    });
    // رابط استرجاع فاشل (منتهي/مستعمل): رسالة مفهومة مع طريق لطلب رابط جديد بدل التجاهل الصامت.
    ref.listen(recoveryLinkErrorProvider, (_, next) {
      if (next is! AsyncData) return;
      _messengerKey.currentState
        ?..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(
              tr('رابط الاسترجاع ده مش شغال (يمكن انتهت صلاحيته أو اتفتح قبل كده). اطلب رابط جديد.', 'This recovery link is not working (it may have expired or been opened before). Request a new link.'),
            ),
            action: SnackBarAction(
              label: tr('طلب رابط جديد', 'Request new link'),
              onPressed: () => router.go('/forgot-password'),
            ),
          ),
        );
    });
    UiLang.english = switch (settings.language) {
      MizanLanguage.ar => false,
      MizanLanguage.en => true,
      MizanLanguage.system =>
        WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'en',
    };
    return MaterialApp.router(
      scaffoldMessengerKey: _messengerKey,
      title: 'ميزان', // l10n-ok: app brand name
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.light(),
      darkTheme: MizanTheme.dark(),
      themeMode: switch (settings.themeMode) {
        MizanThemeMode.dark => ThemeMode.dark,
        MizanThemeMode.light => ThemeMode.light,
        MizanThemeMode.system => ThemeMode.system,
      },
      locale: switch (settings.language) {
        MizanLanguage.ar => const Locale('ar'),
        MizanLanguage.en => const Locale('en'),
        MizanLanguage.system => null,
      },
      supportedLocales: AppStrings.supportedLocales,
      localeResolutionCallback: (l, supported) => supported.firstWhere(
        (s) => s.languageCode == l?.languageCode,
        orElse: () => const Locale('ar'),
      ),
      localizationsDelegates: [
        AppStrings.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      routerConfig: router,
      // بوّابة القفل فوق التطبيق كله: تغطي كل المحتوى والأرقام والمسارات حتى الفتح (19.5).
      // PopScope يمنع زر الرجوع من تجاوز البوّابة للمحتوى خلفها.
      builder: (context, child) => PopScope(
        canPop: !locked,
        child: Stack(
          children: [
            KeyedSubtree(
              key: ValueKey(UiLang.english),
              child: NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n.depth == 0) {
                    if (n is ScrollStartNotification) {
                      MizanTilt.instance.scrolling = true;
                    }
                    if (n is ScrollEndNotification) {
                      MizanTilt.instance.scrolling = false;
                    }
                  }
                  return false;
                },
                child: ContentWidth(child: child ?? const SizedBox.shrink()),
              ),
            ),
            if (locked)
              const Positioned.fill(
                // لا استعادة محلية ولا مسح بلا إعادة مصادقة موثقة (19.5) —
                // شرح «نسيت الرقم» يظهر داخل شاشة القفل نفسها والقفل باقٍ.
                child: LockScreen(),
              ),
            // افتتاحية الإطلاق: فوق كل شيء مرة واحدة عند الإقلاع البارد، لا تمنع
            // جاهزية التطبيق تحتها، تُتخطى بلمسة، ولا تظهر لمن يقلّل الحركة.
            if (_introShowing)
              Positioned.fill(
                child: LaunchIntro(
                  onDone: () => setState(() => _introShowing = false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// يُستعمل لتوجيه نقر الإشعار (main.dart).
final appRouterProvider = Provider<GoRouter>(
  (ref) => ref.watch(_routerProvider),
);

final _routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    errorBuilder: (c, s) => const NotFoundScreen(),
    routes: [
      StatefulShellRoute(
        builder: (context, state, shell) => _Shell(shell: shell),
        navigatorContainerBuilder: (context, shell, children) =>
            MizanTabSwitcher(index: shell.currentIndex, children: children),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                pageBuilder: (c, s) => mizanPage(s, const HomeScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/prices',
                pageBuilder: (c, s) => mizanPage(s, const PricesScreen()),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/wallet',
                builder: (c, s) => WalletScreen(
                  fromWeekly: s.uri.queryParameters['from'] == 'weekly',
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/alerts',
                pageBuilder: (c, s) => mizanPage(
                  s,
                  AlertsScreen(
                    initialFired: s.uri.queryParameters['tab'] == 'fired',
                  ),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/more',
                pageBuilder: (c, s) => mizanPage(s, const MoreScreen()),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/prices/:asset',
        pageBuilder: (c, s) =>
            mizanPage(s, AssetScreen(code: s.pathParameters['asset']!)),
      ),
      GoRoute(
        path: '/converter',
        pageBuilder: (c, s) => mizanPage(s, const ConverterScreen()),
      ),
      GoRoute(
        path: '/zakat',
        pageBuilder: (c, s) => mizanPage(s, const ZakatScreen()),
      ),
      GoRoute(
        path: '/compare',
        pageBuilder: (c, s) => mizanPage(s, const CompareScreen()),
      ),
      GoRoute(
        path: '/jewelry',
        pageBuilder: (c, s) => mizanPage(s, const JewelryScreen()),
      ),
      GoRoute(
        path: '/sync-conflicts',
        pageBuilder: (c, s) => mizanPage(s, const SyncConflictsScreen()),
      ),
      GoRoute(
        path: '/reset-password',
        pageBuilder: (c, s) => mizanPage(s, const ResetPasswordScreen()),
      ),
      GoRoute(
        path: '/admin',
        pageBuilder: (c, s) => mizanPage(
          s,
          ProviderScope.containerOf(c).read(adminAccessProvider)
              ? const AdminStatusScreen()
              : const NotFoundScreen(),
        ),
      ),
      GoRoute(path: '/reset-callback', redirect: (c, s) => '/reset-password'),
      GoRoute(
        path: '/login',
        pageBuilder: (c, s) => mizanPage(s, const LoginScreen()),
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (c, s) =>
            mizanPage(s, const LoginScreen(startRegister: true)),
      ),
      GoRoute(
        path: '/forgot-password',
        pageBuilder: (c, s) => mizanPage(s, const ForgotPasswordScreen()),
      ),
      GoRoute(
        path: '/settings',
        pageBuilder: (c, s) => mizanPage(
          s,
          Scaffold(
            appBar: AppBar(title: Text(c.t.settings)),
            body: const MoreScreen(settingsOnly: true),
          ),
        ),
      ),
      GoRoute(
        path: '/legal/privacy',
        pageBuilder: (c, s) =>
            mizanPage(s, const LegalScreen(kind: LegalKind.privacy)),
      ),
      GoRoute(
        path: '/legal/terms',
        pageBuilder: (c, s) =>
            mizanPage(s, const LegalScreen(kind: LegalKind.terms)),
      ),
    ],
  );
});

class _Shell extends ConsumerWidget {
  const _Shell({required this.shell});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final t = context.t;
    final titles = [
      t.tabHome,
      t.tabPrices,
      t.tabWallet,
      t.tabAlerts,
      t.tabMore,
    ];
    final ltr = Directionality.of(context) == TextDirection.ltr;
    // عدّاد التنبيهات غير المقروءة على أيقونة «التنبيهات» (نفس مصدر صف الرئيسية).
    final unread = (ref.watch(alertEventsProvider).value ?? const [])
        .where((e) => !e.read)
        .length;
    return Directionality(
      textDirection: Directionality.of(context),
      child: AnnotatedRegion<SystemUiOverlayStyle>(
       value: SystemUiOverlayStyle(
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarContrastEnforced: false,
        systemNavigationBarIconBrightness: Theme.of(context).brightness == Brightness.light ? Brightness.dark : Brightness.light,
       ),
       child: Scaffold(
        extendBody: true,
        drawer: MizanDrawer(
          currentTab: shell.currentIndex,
          showAdmin: ref.watch(adminAccessProvider),
          unreadAlerts: unread,
          onTab: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
        appBar: AppBar(
          backgroundColor: p.bg.withValues(alpha: 0.9),
          title: Text(titles[shell.currentIndex]),
          centerTitle: false,
          actions: const [AccountMenuButton()],
        ),
        body: Column(
          children: [
            const OfflineBanner(),
            Expanded(child: shell),
          ],
        ),
        bottomNavigationBar: WaveNav(
          labels: titles,
          mirrored: ltr,
          currentIndex: shell.currentIndex,
          unreadAlerts: unread,
          onTap: (i) =>
              shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
       ),
      ),
    );
  }
}
