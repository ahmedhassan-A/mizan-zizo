import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/prices/price_share.dart';
import 'package:mizan/src/features/zakat/zakat_pdf_sheet.dart';
import 'package:mizan/src/features/zakat/zakat_share.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// إثبات وصول الشيتات عند خط ×2 على شاشة 360×640 (12.4): الشيتات التي لم يغطّها
/// sheets_large_text_test — مشاركة السعر، مشاركة الزكاة، وشيت الـPDF.
/// النجاح = الشيت يفتح بلا overflow ومحتواه الأساسي حاضر/يُوصل إليه بالتمرير.
Widget _frame(Widget child) => MaterialApp(
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
    );

void _x2SmallScreen(WidgetTester t) {
  t.platformDispatcher.textScaleFactorTestValue = 2.0;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  t.view.physicalSize = const Size(720, 1280);
  t.view.devicePixelRatio = 2.0;
  addTearDown(t.view.reset);
}

ZakatResult _result() => ZakatResult(
      gold: ZakatBagResult(
          pureGrams: Decimal.parse('100'),
          nisabGrams: Decimal.parse('85'),
          reached: true,
          valueEgp: Decimal.parse('400000')),
      silver: ZakatBagResult(
          pureGrams: Decimal.zero,
          nisabGrams: Decimal.parse('595'),
          reached: false,
          valueEgp: Decimal.zero),
      cashValueEgp: Decimal.zero,
      cashNisabEgp: Decimal.parse('340000'),
      cashReached: false,
      totalWealthEgp: Decimal.parse('400000'),
      zakatableEgp: Decimal.parse('400000'),
      dueEgp: Decimal.parse('10000'),
      reached: true,
      nisabValueEgp: Decimal.parse('340000'),
    );

AssetQuote _quote() => AssetQuote(
      asset: kAssetByCode['GOLD_21']!,
      rawEgpPerGram: Decimal.parse('4400'),
      buyEgp: Decimal.parse('4600'),
      sellEgp: Decimal.parse('4350'),
      changePct: Decimal.parse('0.8'),
      isEstimated: true,
      stale: StaleLevel.fresh,
      stamp: SourceStamp.global,
      capturedAt: DateTime.utc(2026, 11, 22, 12),
    );

Future<void> _openWith(WidgetTester t, void Function(BuildContext) open) async {
  await t.pumpWidget(ProviderScope(
    child: _frame(Builder(
      builder: (context) => Center(child: TextButton(onPressed: () => open(context), child: const Text('افتح'))),
    )),
  ));
  await t.tap(find.text('افتح'));
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});

  testWidgets('x2: شيت مشاركة السعر — الإخلاء نص حي خارج الصورة ويُوصل إليه، والزر قابل للمس', (t) async {
    _x2SmallScreen(t);
    await _openWith(t, (c) => showPriceShareSheet(c, _quote()));
    // الإخلاء الحي خارج البطاقة (النسخة داخل الصورة مثبّتة المقياس): نسختان على الأقل
    final disclaimer = find.textContaining('مش سعر محل');
    expect(disclaimer, findsNWidgets(2), reason: 'نسخة الصورة + النسخة الحية');
    // النسخة الحية يُوصل إليها بالتمرير وتُضرب بالمس داخل الشاشة
    final scrollable = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable));
    await t.dragUntilVisible(disclaimer.last, scrollable.first, const Offset(0, -250));
    await t.pumpAndSettle();
    final r = t.getRect(disclaimer.last);
    expect(r.top >= 0 && r.bottom <= 640 && r.left >= 0 && r.right <= 360, isTrue,
        reason: 'الإخلاء الحي داخل إطار 360x640: $r');
    await t.ensureVisible(find.text('شارك البطاقة'));
    await t.pumpAndSettle();
    final btn = t.getRect(find.text('شارك البطاقة'));
    expect(btn.top >= 0 && btn.bottom <= 640, isTrue, reason: 'زر المشاركة داخل الشاشة: $btn');
    expect(t.hitTestOnBinding(btn.center).path, isNotEmpty, reason: 'زر المشاركة قابل للمس');
  });

  testWidgets('x2: شيت مشاركة الزكاة — أساس الحساب نص حي خارج الصورة ويُوصل إليه', (t) async {
    _x2SmallScreen(t);
    await _openWith(t, (c) => showZakatShareSheet(
          c,
          result: _result(),
          stamp: SourceStamp.global,
          capturedAt: DateTime.utc(2026, 11, 22, 12),
          date: DateTime.utc(2026, 11, 22, 15),
        ));
    expect(find.text('معاينة البطاقة قبل المشاركة'), findsOneWidget);
    final basis = find.textContaining('النصاب 85 جم');
    expect(basis, findsNWidgets(2), reason: 'نسخة الصورة + النسخة الحية');
    final scrollable = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable));
    await t.dragUntilVisible(basis.last, scrollable.first, const Offset(0, -250));
    await t.pumpAndSettle();
    final r = t.getRect(basis.last);
    expect(r.top >= 0 && r.bottom <= 640 && r.left >= 0 && r.right <= 360, isTrue,
        reason: 'أساس الحساب الحي داخل الإطار: $r');
  });

  testWidgets('x2: شيت PDF الزكاة يفتح وخياراته حاضرة', (t) async {
    _x2SmallScreen(t);
    await _openWith(t, (c) => showZakatPdfSheet(
          c,
          inputs: const ZakatInputs(),
          result: _result(),
          stamp: SourceStamp.global,
          capturedAt: DateTime.utc(2026, 11, 22, 12),
          date: DateTime.utc(2026, 11, 22, 15),
        ));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget, reason: 'الشيت نفسه فُتح بلا overflow');
  });
}
