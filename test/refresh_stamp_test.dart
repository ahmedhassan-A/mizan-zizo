import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/home/home_screen.dart';
import 'package:mizan/src/features/prices/prices_screen.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf']) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

Widget _app(Widget home, List<Override> overrides, SpotProvider spot) => ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(spot), ...overrides],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: home)),
      ),
    );



class _Counting implements SpotProvider {
  final inner = MockProvider();
  int calls = 0;
  @override
  Future<SpotBundle> fetch() {
    calls++;
    return inner.fetch();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  for (final entry in {'prices': const PricesScreen() as Widget, 'home': const HomeScreen()}.entries) {
    testWidgets('${entry.key}: pull to refresh asks the provider again', (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      final spot = _Counting();
      await tester.pumpWidget(_app(entry.value, const [], spot));
      await tester.pumpAndSettle();
      final before = spot.calls;
      await tester.fling(find.byType(Scrollable).first, const Offset(0, 400), 1000);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(spot.calls, before + 1);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('tapping the source stamp opens an honest explanation sheet (demo data)', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const PricesScreen(), const [], _Counting()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بيانات تجريبية').first);
    await tester.pumpAndSettle();
    expect(find.text('مصدر السعر'), findsOneWidget);
    expect(find.textContaining('مش أسعار حقيقية'), findsOneWidget);
    expect(find.textContaining('آخر تحديث'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/stamp_sheet_demo.png'));
  });

  testWidgets('prices: screen left open turns outdated after local time passes (no refetch)', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final saved = mizanClock;
    addTearDown(() => mizanClock = saved);
    var now = saved();
    mizanClock = () => now;
    final spot = _Counting();
    await tester.pumpWidget(_app(const PricesScreen(), const [], spot));
    await tester.pumpAndSettle();
    expect(find.text('غير محدّث'), findsNothing);
    final calls = spot.calls;
    now = now.add(const Duration(hours: 7));
    final container = ProviderScope.containerOf(tester.element(find.byType(PricesScreen)));
    container.read(freshnessClockProvider.notifier).touch();
    await tester.pumpAndSettle();
    expect(find.text('غير محدّث'), findsWidgets);
    expect(find.textContaining('لو هتشتري'), findsNothing);
    expect(spot.calls, calls);
  });
}
