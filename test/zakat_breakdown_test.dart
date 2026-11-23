import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/zakat/zakat_screen.dart';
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

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: home)),
      ),
    );


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  for (final scale in [1.0, 2.0]) {
    testWidgets('zakat breakdown accordion at text scale $scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = scale == 2.0 ? const Size(640, 3600) : const Size(780, 2600);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(const ZakatScreen(), const []));
      await tester.pumpAndSettle();
      expect(find.text('تفصيل الحساب'), findsOneWidget);
      // مطوي افتراضيًا.
      expect(find.text('الزكاة المستحقة'), findsNothing);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), '100'); // عيار 21
      await tester.enterText(fields.last, '1000'); // نقد
      await tester.pumpAndSettle();
      await tester.tap(find.text('تفصيل الحساب'));
      await tester.pumpAndSettle();
      expect(find.text('الزكاة المستحقة'), findsOneWidget);
      expect(find.text('النسبة'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('قيمة عيار 21 بالجنيه، تقديرية')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('الزكاة المستحقة: ')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(find.byType(ZakatScreen), matchesGoldenFile('goldens/zakat_breakdown_x${scale.toInt()}.png'));
      handle.dispose();
    });
  }

  testWidgets('19.4/19.8: بلا حساب الشارك والـPDF معطّلان بتلميح «احسب الأول»؛ بعد الحساب يفتح الشارك المعاينة', (tester) async {
    tester.view.physicalSize = const Size(780, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const ZakatScreen(), const []));
    await tester.pumpAndSettle();
    TextButton btn(String label) => tester.widget<TextButton>(find.ancestor(of: find.text(label), matching: find.byType(TextButton)).first);
    expect(btn('شارك النتيجة').onPressed, isNull);
    expect(btn('اطبع أو حمّل PDF').onPressed, isNull);
    expect(find.byTooltip('احسب الأول'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pumpAndSettle();
    expect(btn('شارك النتيجة').onPressed, isNotNull);
    expect(btn('اطبع أو حمّل PDF').onPressed, isNotNull);
    await tester.tap(find.text('شارك النتيجة'));
    await tester.pumpAndSettle();
    // المعاينة الإلزامية تظهر ولا مشاركة قبل ضغط «شارك البطاقة».
    expect(find.text('معاينة البطاقة قبل المشاركة'), findsOneWidget);
    expect(find.text('شارك البطاقة'), findsOneWidget);
  });

  testWidgets('خط 2x على شاشة قصيرة: آخر حقل وزر المشاركة في الزكاة يُوصل إليهما بالتمرير وبحجم لمس 48', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(720, 5000); // طويلة لبناء كل الحقول وإدخال قيمة
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const ZakatScreen(), const []));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(1), '100');
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(720, 1280); // 360x640 منطقي
    await tester.pumpAndSettle();
    final last = find.widgetWithText(TextField, 'النقد بالجنيه المصري');
    final sc = find.byType(Scrollable).first;
    await tester.dragUntilVisible(last, sc, const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(tester.getSize(last).height, greaterThanOrEqualTo(48));
    final share = find.text('شارك النتيجة');
    await tester.dragUntilVisible(share, sc, const Offset(0, 150));
    await tester.pumpAndSettle();
    final btn = find.ancestor(of: share, matching: find.byType(TextButton)).first;
    expect(tester.getSize(btn).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });

  testWidgets('7.6: أقل من النصاب يعرض السطر المحايد، وفوقه يعرض الزكاة 2.5% بالضبط (نقد فقط يُقارن بنصاب الذهب)', (tester) async {
    tester.view.physicalSize = const Size(780, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const ZakatScreen(), const []));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '100');
    await tester.pumpAndSettle();
    expect(find.textContaining('لسه أقل من النصاب'), findsOneWidget);
    expect(find.textContaining('مالك بلغ النصاب'), findsNothing);
    await tester.enterText(find.byType(TextField).last, '100000000');
    await tester.pumpAndSettle();
    expect(find.textContaining('مالك بلغ النصاب، زكاتك:'), findsOneWidget);
    expect(find.textContaining('2,500,000'), findsWidgets);
    expect(find.textContaining('لسه أقل من النصاب'), findsNothing);
  });

  testWidgets('7.6: أسعار قديمة تمنع الحساب كله: لا حقول ولا نتيجة، فقط الرسالة', (tester) async {
    await tester.pumpWidget(_app(const ZakatScreen(), [
      freshBoardProvider.overrideWith((ref) {
        final far = kTestNow.add(const Duration(days: 30));
        return ref.watch(priceBoardProvider).whenData((b) => b.withAgeAt(far));
      }),
    ]));
    await tester.pumpAndSettle();
    expect(find.textContaining('مش هينفع نحسب على أرقام قديمة'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('زكاتك'), findsNothing);
  });

  testWidgets('7.6: الإجمالي والقيمة بجوار الحقل يتحدثان مع الكتابة بلا زر حساب، وحقل فارغ = صفر', (tester) async {
    tester.view.physicalSize = const Size(780, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const ZakatScreen(), const []));
    await tester.pumpAndSettle();
    expect(find.text('احسب'), findsNothing);
    expect(find.textContaining('إجمالي مالك: '), findsOneWidget);
    final before = tester.widget<Text>(find.textContaining('إجمالي مالك: ')).data;
    await tester.enterText(find.widgetWithText(TextField, 'النقد بالجنيه المصري'), '12345');
    await tester.pumpAndSettle();
    final after = tester.widget<Text>(find.textContaining('إجمالي مالك: ')).data;
    expect(after, isNot(before));
    expect(after, contains('12,345'));
    // قيمة الحقل المجاورة: «—» لحقل فارغ ثم رقم بعد الإدخال.
    final g24 = find.widgetWithText(TextField, 'عيار 24');
    expect(g24, findsOneWidget);
    await tester.enterText(g24, '10');
    await tester.pumpAndSettle();
    final withGold = tester.widget<Text>(find.textContaining('إجمالي مالك: ')).data!;
    expect(withGold, isNot(after));
  });
}
