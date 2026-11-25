import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/price_history.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:mizan/src/features/compare/compare_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_rewarded_gateway.dart';

class _Empty implements PriceHistorySource {
  @override
  Future<List<DatedPrice>> series(String assetCode) async => const [];
  @override
  Future<DatedPrice?> priceOn(String assetCode, DateTime date) async => null;
  @override
  Future<(DateTime, DateTime)?> trustedRange(String assetCode) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  Widget wrap(RewardedAdOutcome o, {RewardedAdGateway? gateway}) =>
      ProviderScope(
        overrides: [
          rewardedAdGatewayProvider.overrideWithValue(
            gateway ??
                (o == RewardedAdOutcome.unavailable
                    ? const UnavailableRewardedAdGateway()
                    : outcomeGateway(o)),
          ),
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
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(() => mizanClock = DateTime.now);

  const titles = {
    RewardedAdOutcome.dismissed: (
      'الإعلان اتقفل قبل ما يخلص',
      'The ad was closed early',
    ),
    RewardedAdOutcome.failed: (
      'مقدرناش نعرض الإعلان',
      'We could not show the ad',
    ),
    RewardedAdOutcome.unavailable: (
      'الإعلانات مش متاحة دلوقتي',
      'Ads are not available right now',
    ),
    RewardedAdOutcome.consentRequired: (
      'محتاجين موافقتك على الإعلانات',
      'Ad consent is needed',
    ),
    RewardedAdOutcome.accountChanged: (
      'الحساب اتغير أثناء الإعلان',
      'The account changed during the ad',
    ),
  };
  for (final english in [false, true]) {
    for (final e in titles.entries) {
      final o = e.key;
      testWidgets(
        '${english ? "EN" : "AR"} $o: its own dialog, tool stays locked',
        (tester) async {
          UiLang.english = english;
          addTearDown(() => UiLang.english = false);
          tester.view.physicalSize = const Size(780, 1688);
          tester.view.devicePixelRatio = 2.0;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(wrap(o));
          await tester.pumpAndSettle();
          final open = english
              ? 'Open it by watching an ad'
              : 'افتحها بمشاهدة إعلان';
          await tester.tap(find.text(open));
          await tester.pumpAndSettle();
          expect(find.text(english ? e.value.$2 : e.value.$1), findsOneWidget);
          for (final other in titles.entries.where((x) => x.key != o)) {
            expect(
              find.text(english ? other.value.$2 : other.value.$1),
              findsNothing,
            );
          }
          await tester.tap(find.text(english ? 'OK' : 'تمام'));
          await tester.pumpAndSettle();
          expect(find.text(open), findsOneWidget);
        },
      );
    }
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

  for (final english in [false, true]) {
    testWidgets(
      '${english ? "EN" : "AR"} accountChanged body: reward returns only within the 12 hours',
      (tester) async {
        UiLang.english = english;
        addTearDown(() => UiLang.english = false);
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(wrap(RewardedAdOutcome.accountChanged));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            english ? 'Open it by watching an ad' : 'افتحها بمشاهدة إعلان',
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            english ? 'within the 12 hours' : 'خلال الـ 12 ساعة',
          ),
          findsOneWidget,
        );
      },
    );
  }

  testWidgets(
    'UI: earned callback AFTER the dialog said dismissed unlocks the tool without restart (and closing the dialog first is fine)',
    (tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      final g = FakeRewardedGateway(() async => RewardedAdOutcome.dismissed);
      await tester.pumpWidget(wrap(RewardedAdOutcome.dismissed, gateway: g));
      await tester.pumpAndSettle();
      await tester.tap(find.text('افتحها بمشاهدة إعلان'));
      await tester.pumpAndSettle();
      expect(find.text('الإعلان اتقفل قبل ما يخلص'), findsOneWidget);
      await tester.tap(find.text('تمام'));
      await tester.pumpAndSettle();
      expect(
        find.text('افتحها بمشاهدة إعلان'),
        findsOneWidget,
        reason: 'still locked',
      );
      g.onEarned!(); // genuine SDK earned event arriving after the UI said dismissed
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.text('افتحها بمشاهدة إعلان'), findsNothing);
      expect(find.text('قارن'), findsOneWidget);
    },
  );
}
