import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data/alerts_providers.dart';
import 'data/settings.dart';
import 'features/alerts/alerts_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';
import 'features/jewelry/jewelry_screen.dart';
import 'features/auth/forgot_screen.dart';
import 'features/widgets/offline_banner.dart';
import 'features/legal/legal_screen.dart';
import 'features/more/more_screen.dart';
import 'features/more/not_found_screen.dart';
import 'features/prices/asset_screen.dart';
import 'features/prices/prices_screen.dart';
import 'features/wallet/wallet_screen.dart';
import 'features/zakat/zakat_screen.dart';
import 'nav/wave_nav.dart';
import 'theme/app_theme.dart';

/// التطبيق: RTL عربي بالكامل (5.8) مع الثيم الغامق افتراضيًّا.
class MizanApp extends ConsumerWidget {
  const MizanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final router = ref.watch(_routerProvider);
    // يُبقي سلك تقييم التنبيهات حيًّا طوال عمر التطبيق (11.2).
    ref.watch(alertEvaluationProvider);
    return MaterialApp.router(
      title: 'ميزان',
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.light(),
      darkTheme: MizanTheme.dark(),
      themeMode: switch (settings.themeMode) {
        MizanThemeMode.dark => ThemeMode.dark,
        MizanThemeMode.light => ThemeMode.light,
        MizanThemeMode.system => ThemeMode.system,
      },
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
    );
  }
}

final _routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/',
    errorBuilder: (c, s) => const NotFoundScreen(),
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _Shell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/', builder: (c, s) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/prices', builder: (c, s) => const PricesScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/wallet', builder: (c, s) => const WalletScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/alerts', builder: (c, s) => const AlertsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/more', builder: (c, s) => const MoreScreen()),
          ]),
        ],
      ),
      GoRoute(path: '/prices/:asset', builder: (c, s) => AssetScreen(code: s.pathParameters['asset']!)),
      GoRoute(path: '/zakat', builder: (c, s) => const ZakatScreen()),
      GoRoute(path: '/jewelry', builder: (c, s) => const JewelryScreen()),
      GoRoute(path: '/login', builder: (c, s) => const LoginScreen()),
      GoRoute(path: '/register', builder: (c, s) => const LoginScreen(startRegister: true)),
      GoRoute(path: '/forgot-password', builder: (c, s) => const ForgotPasswordScreen()),
      GoRoute(path: '/legal/privacy', builder: (c, s) => const LegalScreen(kind: LegalKind.privacy)),
      GoRoute(path: '/legal/terms', builder: (c, s) => const LegalScreen(kind: LegalKind.terms)),
    ],
  );
});

class _Shell extends StatelessWidget {
  const _Shell({required this.shell});

  final StatefulNavigationShell shell;

  static const _titles = ['الرئيسية', 'الأسعار', 'المحفظة', 'التنبيهات', 'المزيد'];

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        extendBody: true,
        appBar: AppBar(
          backgroundColor: p.bg.withValues(alpha: 0.9),
          title: Text(_titles[shell.currentIndex]),
          centerTitle: false,
        ),
        body: Column(
          children: [
            const OfflineBanner(),
            Expanded(child: shell),
          ],
        ),
        bottomNavigationBar: WaveNav(
          currentIndex: shell.currentIndex,
          onTap: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
        ),
      ),
    );
  }
}
