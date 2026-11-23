import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/prices/prices_screen.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  testWidgets('prices loading shows skeleton blocks, not a spinner, with a spoken label', (tester) async {
    tester.view.physicalSize = const Size(780, 1000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final c = Completer<PriceBoard>();
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(ProviderScope(
      overrides: [priceBoardProvider.overrideWith((ref) => c.future)],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: const PricesScreen()),
      ),
    ));
    await tester.pump();
    expect(find.byType(SkeletonBlocks), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.bySemanticsLabel('بيحمّل'), findsOneWidget);
    await expectLater(find.byType(PricesScreen), matchesGoldenFile('goldens/skeleton_prices.png'));
    handle.dispose();
  });
}
