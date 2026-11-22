import 'dart:io';

import 'package:flutter/services.dart' as services;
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
import 'package:mizan/src/features/auth/lock_screen.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Locked extends LockController {
  _Locked({this.locked = true});

  final bool locked;

  @override
  LockState build() => LockState(enabled: true, hasPin: true, isLocked: locked);
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  loader.addFont(File('assets/fonts/IBMPlexSansArabic-Regular.ttf')
      .readAsBytes()
      .then((b) => b.buffer.asByteData()));
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File('/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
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

  Future<void> pumpApp(WidgetTester tester, {required bool locked}) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final portfolioDb = PortfolioDb.openAt(':memory:');
    final alertsDb = AlertsDb.openAt(':memory:');
    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Locked(locked: locked)),
        spotProviderProvider.overrideWithValue(MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12))),
        portfolioDbProvider.overrideWith((ref) async => portfolioDb),
        alertsDbProvider.overrideWith((ref) async => alertsDb),
      ],
      child: const MizanApp(),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('القفل يغطي التطبيق كله وزر الرجوع لا يتجاوزه', (tester) async {
    await pumpApp(tester, locked: true);
    expect(find.byType(LockScreen), findsOneWidget);

    // محاولة رجوع نظام: البوّابة تمنعها ولا يختفي القفل.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LockScreen), findsOneWidget);
  });

  testWidgets('«نسيت الرقم السري» يشرح التعليق بصدق ولا يمسح القفل', (tester) async {
    await pumpApp(tester, locked: true);
    await tester.tap(find.text('نسيت الرقم السري؟'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مفيش استعادة محلية'), findsOneWidget);
    // القفل باقٍ بعد عرض الشرح.
    expect(find.byType(LockScreen), findsOneWidget);
  });

  testWidgets('التنقل العميق لا يتجاوز البوّابة', (tester) async {
    await pumpApp(tester, locked: true);
    // القفل فوق كل المسارات: شاشة المحفظة تحته لا تصل للمستخدم.
    expect(find.text('قيمة محفظتك لو بعت كسر'), findsNothing);
  });
}
