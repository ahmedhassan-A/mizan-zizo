import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart' show kMaxContentWidth;
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Unlocked extends LockController {
  @override
  LockState build() => LockState(enabled: false, hasPin: false, isLocked: false);
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async {
    await _fonts();
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
  });

  Future<void> pumpApp(WidgetTester tester, {Size size = const Size(780, 1688)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final portfolioDb = PortfolioDb.openAt(':memory:');
    final alertsDb = AlertsDb.openAt(':memory:');
    addTearDown(portfolioDb.close);
    addTearDown(alertsDb.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Unlocked()),
        spotProviderProvider.overrideWithValue(MockProvider()),
        portfolioDbProvider.overrideWith((ref) async => portfolioDb),
        alertsDbProvider.overrideWith((ref) async => alertsDb),
      ],
      child: const MizanApp(),
    ));
    await tester.pumpAndSettle();
  }

  /// ينقر تبويبًا في شريط التنقّل السفلي ويتأكد من عنوان الـAppBar.
  Future<void> expectTab(WidgetTester tester, String label) async {
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text(label)),
      findsOneWidget,
      reason: 'عنوان الـAppBar بعد فتح «$label»',
    );
  }

  testWidgets('قفل التطبيق: ورقة الرقم السري وتحذيرها فوق شريط التنقل لا تحته', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('المزيد').last);
    await tester.pumpAndSettle();
    final sw = find.text('قفل التطبيق');
    await tester.scrollUntilVisible(sw, 300, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(sw);
    await tester.pumpAndSettle();
    await expectLater(find.byType(MizanApp), matchesGoldenFile('goldens/lock_sheet_over_nav.png'));
    final navTop = tester.getRect(find.byType(WaveNav)).top;
    final warn = tester.getRect(find.byIcon(Icons.warning_amber_rounded));
    final btn = tester.getRect(find.byType(FilledButton).last);
    expect(find.byType(WaveNav).hitTestable(), findsNothing, reason: 'الورقة تغطي شريط التنقل');
    expect(btn.bottom, lessThanOrEqualTo(tester.view.physicalSize.height / 2), reason: 'زر التفعيل داخل الشاشة');
    // ignore: avoid_print
    print('navTop=$navTop warn=$warn btn=$btn');
  });
}
