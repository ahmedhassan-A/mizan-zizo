import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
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

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final portfolioDb = PortfolioDb.openAt(':memory:');
    final alertsDb = AlertsDb.openAt(':memory:');
    addTearDown(portfolioDb.close);
    addTearDown(alertsDb.close);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Unlocked()),
        spotProviderProvider.overrideWithValue(MockProvider(capturedAt: DateTime.utc(2026, 11, 22, 12))),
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

  testWidgets('التنقّل الكامل بالغلاف: التبويبات الخمسة تفتح شاشاتها', (tester) async {
    await pumpApp(tester);
    // البداية على الرئيسية.
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('الرئيسية')), findsOneWidget);
    await expectTab(tester, 'الأسعار');
    await expectTab(tester, 'المحفظة');
    await expectTab(tester, 'التنبيهات');
    await expectTab(tester, 'المزيد');
    await expectTab(tester, 'الرئيسية');
  });

  testWidgets('مسار تفصيلي من الأسعار إلى شاشة الأصل والرجوع', (tester) async {
    await pumpApp(tester);
    await expectTab(tester, 'الأسعار');
    // بطاقة الأصل تفتح شاشة الأصل.
    await tester.tap(find.text('ذهب عيار 24').first);
    await tester.pumpAndSettle();
    // شاشة الأصل فُتحت فوق الغلاف: AppBar باسم الأصل.
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('ذهب عيار 24')), findsOneWidget);
    // رجوع يعيد شاشة الأسعار داخل الغلاف.
    GoRouter.of(tester.element(find.byType(Scaffold).first)).pop();
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('الأسعار')), findsOneWidget);
  });

  testWidgets('مسار غير معروف يعرض شاشة 404', (tester) async {
    await pumpApp(tester);
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/masar-ghayer-mawgood');
    await tester.pumpAndSettle();
    expect(find.text('الصفحة دي مش موجودة'), findsOneWidget);
  });

  testWidgets('روابط عميقة: الزكاة والمقارنة والخصوصية تُفتح من الموجّه', (tester) async {
    await pumpApp(tester);
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/zakat');
    await tester.pumpAndSettle();
    expect(find.text('حاسبة الزكاة'), findsOneWidget);
    router.go('/compare');
    await tester.pumpAndSettle();
    expect(find.text('قارن بين تاريخين'), findsOneWidget);
    router.go('/legal/privacy');
    await tester.pumpAndSettle();
    expect(find.text('سياسة الخصوصية'), findsOneWidget);
  });
}
