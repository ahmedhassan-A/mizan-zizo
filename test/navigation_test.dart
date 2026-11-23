import 'support/flutter_paths.dart';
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

  testWidgets('768 عرضًا: الغلاف والتنقل والنوافذ السفلية داخل عمود 600 ومتمركزة', (tester) async {
    await pumpApp(tester, size: const Size(1536, 2048));
    // الغلاف (Scaffold) لا يتجاوز العرض الأقصى ومتمركز.
    final scaffold = tester.getRect(find.byType(Scaffold).first);
    expect(scaffold.width, kMaxContentWidth);
    expect(scaffold.center.dx, closeTo(384, 0.5));
    // شريط التنقل داخل العمود.
    final nav = tester.getRect(find.text('المزيد').last);
    expect(nav.left, greaterThanOrEqualTo(scaffold.left));
    expect(nav.right, lessThanOrEqualTo(scaffold.right));
    // نافذة سفلية: تُفتح داخل نفس العمود، لا بعرض الشاشة كلها.
    final ctx = tester.element(find.byType(Scaffold).first);
    showModalBottomSheet<void>(
      context: ctx,
      builder: (_) => const SizedBox(height: 200, child: Center(child: Text('نافذة اختبار'))),
    );
    await tester.pumpAndSettle();
    final sheet = tester.getRect(find.ancestor(of: find.text('نافذة اختبار'), matching: find.byType(BottomSheet)).first);
    expect(sheet.width, lessThanOrEqualTo(kMaxContentWidth));
    expect(sheet.left, greaterThanOrEqualTo(scaffold.left - 0.5));
    // تبويب جديد يعمل في العرض العريض.
    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    await expectTab(tester, 'الأسعار');
  });
}
