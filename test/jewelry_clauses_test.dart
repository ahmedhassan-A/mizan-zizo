import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/jewelry/jewelry_screen.dart';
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

  Future<void> pump(WidgetTester t, List<Override> o) async {
    t.view.physicalSize = const Size(780, 3000);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(const JewelryScreen(), o));
    await t.pumpAndSettle();
  }

  testWidgets('7.7: فاتورة بندًا بندًا + بيع الكسر + الخسارة + جملة الشرح، وتبديل وضع المصنعية يحفظ المدخل الآخر', (t) async {
    await pump(t, const []);
    await t.enterText(find.widgetWithText(TextField, 'الوزن بالجرام'), '10');
    await t.enterText(find.widgetWithText(TextField, 'المصنعية (جنيه للجرام)'), '150');
    await t.pumpAndSettle();
    for (final l in ['قيمة الذهب الخام', 'المصنعية', 'الإجمالي «لو هتشتري»', '«لو هتبيع كسر»', 'الخسارة مقابل الفاتورة']) {
      expect(find.text(l), findsOneWidget, reason: l);
    }
    expect(find.textContaining('المحل بيرجعلك سعر المعدن بس'), findsOneWidget);
    expect(find.byKey(const Key('jewelry-stale-note')), findsNothing, reason: 'سعر حديث: لا سطر قِدم');
    expect(find.text('تقديري'), findsWidgets);
    // تبديل إلى النسبة ثم الرجوع: قيمة الجنيه/جرام لا تضيع.
    await t.tap(find.text('نسبة %'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'المصنعية (نسبة من قيمة الذهب)'), findsOneWidget);
    await t.tap(find.text('جنيه/جرام'));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.widgetWithText(TextField, 'المصنعية (جنيه للجرام)'), matching: find.text('150')), findsOneWidget);
  });

  testWidgets('7.7: الضغط على صف في مقارنة العيارات ينقل عياره للحاسبة؛ الأغلى والأرخص ظاهران', (t) async {
    await pump(t, const []);
    await t.enterText(find.widgetWithText(TextField, 'الوزن بالجرام'), '10');
    await t.pumpAndSettle();
    expect(find.text('الأغلى '), findsOneWidget);
    expect(find.text('الأرخص '), findsOneWidget);
    expect(tester(t).value, 21);
    await t.ensureVisible(find.widgetWithText(ListTile, 'عيار 18'));
    await t.tap(find.widgetWithText(ListTile, 'عيار 18'));
    await t.pumpAndSettle();
    expect(tester(t).value, 18);
  });

  testWidgets('7.7: قِدم شديد يخفي بيع الكسر والخسارة والجملة ويبقي «لو هتشتري» موسومًا', (t) async {
    // بعد 30 يومًا من لقطة السعر: لوحة مُعمَّرة وساعة التطبيق على نفس اللحظة فيظهر العمر الحقيقي.
    final saved = mizanClock;
    addTearDown(() => mizanClock = saved);
    final far = kTestNow.add(const Duration(days: 30));
    await pump(t, [
      freshBoardProvider.overrideWith((ref) => ref.watch(priceBoardProvider).whenData((b) => b.withAgeAt(far))),
    ]);
    mizanClock = () => far; // اللقطة التُقطت قبل 30 يومًا بساعة التطبيق؛ العرض يحسب العمر منها.
    await t.enterText(find.widgetWithText(TextField, 'الوزن بالجرام'), '10');
    await t.pumpAndSettle();
    expect(find.text('الإجمالي «لو هتشتري»'), findsOneWidget);
    expect(find.text('تقديري'), findsWidgets);
    // مصدر السعر وعمره ظاهران، وسطر القِدم يقول صراحة إن الرقم ليس سعر اللحظة.
    expect(find.byKey(const Key('jewelry-stale-note')), findsOneWidget);
    expect(find.textContaining('مش سعر دلوقتي'), findsOneWidget);
    expect(find.text('غير محدّث'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/jewelry_stale_outdated.png'));
    expect(find.text('«لو هتبيع كسر»'), findsNothing);
    expect(find.text('الخسارة مقابل الفاتورة'), findsNothing);
    expect(find.textContaining('المحل بيرجعلك'), findsNothing);
  });
}

DropdownButton<int> tester(WidgetTester t) => t.widget<DropdownButton<int>>(find.byType(DropdownButton<int>));
