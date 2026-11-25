import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:mizan/src/features/compare/compare_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Empty implements PriceHistorySource {
  @override
  Future<List<DatedPrice>> series(String assetCode) async => const [];
  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async => null;
  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async => null;
}

class _G implements RewardedAdGateway {
  _G(this.o);
  final RewardedAdOutcome o;
  @override
  Future<RewardedAdOutcome> showRewarded() async => o;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  Widget wrap(RewardedAdOutcome o) => ProviderScope(
    overrides: [
      rewardedAdGatewayProvider.overrideWithValue(_G(o)),
      priceHistoryProvider.overrideWithValue(_Empty()),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: const CompareScreen(),
    ),
  );

  setUp(() {
    mizanClock = () => DateTime(2026, 11, 25, 12, 0);
  });
  tearDown(() => mizanClock = DateTime.now);

  for (final o in [RewardedAdOutcome.dismissed, RewardedAdOutcome.failed]) {
    testWidgets(
      '$o: dialog says so, tool stays locked, no "not connected" text',
      (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(wrap(o));
        await tester.pumpAndSettle();
        await tester.tap(find.text('افتحها بمشاهدة إعلان'));
        await tester.pumpAndSettle();
        expect(find.textContaining('الإعلانات لسه مش مربوطة'), findsNothing);
        await tester.tap(find.text('تمام'));
        await tester.pumpAndSettle();
        expect(find.text('قارن'), findsNothing);
        expect(find.text('افتحها بمشاهدة إعلان'), findsOneWidget);
      },
    );
  }

  testWidgets('earned: the tool opens', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(wrap(RewardedAdOutcome.earned));
    await tester.pumpAndSettle();
    await tester.tap(find.text('افتحها بمشاهدة إعلان'));
    await tester.pumpAndSettle();
    expect(find.text('قارن'), findsOneWidget);
    expect(find.text('افتحها بمشاهدة إعلان'), findsNothing);
  });
}
