import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/app.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Unlocked extends LockController {
  @override
  LockState build() =>
      LockState(enabled: false, hasPin: false, isLocked: false);
}

AlertEvent _e(String id, {required bool read}) => AlertEvent(
  id: id,
  alertId: 'a',
  priceEgp: Decimal.parse('100'),
  firedAt: DateTime(2026, 11, 25),
  read: read,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (call) async => null,
        );
  });

  Future<void> pump(WidgetTester t, List<AlertEvent> events) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final pdb = PortfolioDb.openAt(':memory:');
    final adb = AlertsDb.openAt(':memory:');
    addTearDown(pdb.close);
    addTearDown(adb.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          lockProvider.overrideWith(() => _Unlocked()),
          spotProviderProvider.overrideWithValue(MockProvider()),
          portfolioDbProvider.overrideWith((ref) async => pdb),
          alertsDbProvider.overrideWith((ref) async => adb),
          alertEventsProvider.overrideWith((ref) async => events),
        ],
        child: const MizanApp(),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('bottom nav badge shows the count of UNREAD alert events only', (
    t,
  ) async {
    await pump(t, [
      _e('1', read: false),
      _e('2', read: false),
      _e('3', read: true),
    ]);
    expect(
      find.descendant(of: find.byType(WaveNav), matching: find.text('2')),
      findsOneWidget,
    );
  });

  testWidgets('no unread: no badge number in the nav', (t) async {
    await pump(t, [_e('1', read: true)]);
    for (final n in ['1', '2', '3']) {
      expect(
        find.descendant(of: find.byType(WaveNav), matching: find.text(n)),
        findsNothing,
      );
    }
  });
}
