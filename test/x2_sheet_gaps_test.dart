import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/assets/catalog.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/features/zakat/zakat_history.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/data/pricing_service.dart';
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

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

ZakatRecord _rec(String id, String gold, DateTime at) {
  Decimal dd(String x) => Decimal.parse(x);
  final inputs = ZakatInputs(goldGramsByKarat: {21: dd(gold), 18: dd('10.5')}, silverGramsByPurity: const {}, cashEgp: dd('50000'));
  final result = ZakatEngine().compute(inputs,
      gold24GramPriceEgp: dd('4000'),
      goldGramPriceByKarat: {24: dd('4000'), 21: dd('3500'), 18: dd('3000'), 14: dd('2300')},
      silverGramPriceByPurity: {999: dd('50'), 925: dd('46'), 800: dd('40')});
  final data = buildZakatReportData(
      inputs: inputs, result: result, format: MizanFormat(MizanNumerals.latn),
      stamp: SourceStamp.demo, capturedAt: DateTime(2026, 11, 22, 12, 30), date: at);
  return ZakatRecord(id: id, savedAt: at.toUtc(), dueText: MizanFormat(MizanNumerals.latn).egpExact(result.dueEgp),
      reached: result.reached, reportJson: data.encode());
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
    final btnFinder = find.ancestor(of: find.text('شارك البطاقة'), matching: find.byType(FilledButton));
    final btn = t.getRect(btnFinder);
    expect(btn.top >= 0 && btn.bottom <= 640, isTrue, reason: 'زر المشاركة داخل الشاشة: $btn');
    // إثبات مس قوي: كائن الزر نفسه (أو نصّه) في مسار الإصابة، ومُفعَّل
    final btnRender = t.renderObject(btnFinder);
    final labelRender = t.renderObject(find.text('شارك البطاقة'));
    final path = t.hitTestOnBinding(btn.center).path.map((e) => e.target).toList();
    expect(path.contains(btnRender) || path.contains(labelRender), isTrue,
        reason: 'كائن زر المشاركة (أو نصّه) نفسه في مسار الإصابة');
    expect(t.widget<FilledButton>(btnFinder).enabled, isTrue);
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
    // إثبات نهاية التمرير: زر المشاركة (أدنى تحكم) يُوصل إليه ويظهر كاملًا داخل الشاشة وفي مسار الإصابة
    final btnFinder = find.ancestor(of: find.text('شارك البطاقة'), matching: find.byType(FilledButton));
    await t.dragUntilVisible(btnFinder, scrollable.first, const Offset(0, -250));
    await t.pumpAndSettle();
    final btn = t.getRect(btnFinder);
    expect(btn.top >= 0 && btn.bottom <= 640, isTrue, reason: 'زر المشاركة كامل داخل الشاشة عند نهاية التمرير: $btn');
    final btnRender = t.renderObject(btnFinder);
    final labelRender = t.renderObject(find.text('شارك البطاقة'));
    final path = t.hitTestOnBinding(btn.center).path.map((e) => e.target).toList();
    expect(path.contains(btnRender) || path.contains(labelRender), isTrue,
        reason: 'كائن زر المشاركة (أو نصّه) نفسه في مسار الإصابة');
    expect(t.widget<FilledButton>(btnFinder).enabled, isTrue);
    // المفتاحان أيضًا: يُوصل إليهما ويظهران داخل الشاشة وفي مسار الإصابة
    for (final label in ['إظهار إجمالي المال', 'إظهار تفصيل الباقات']) {
      final sw = find.ancestor(of: find.text(label), matching: find.byType(SwitchListTile));
      await t.ensureVisible(sw);
      await t.pumpAndSettle();
      final sr = t.getRect(sw);
      expect(sr.top >= 0 && sr.bottom <= 640, isTrue, reason: '$label داخل الشاشة: $sr');
      final swRender = t.renderObject(sw);
      final swLabelRender = t.renderObject(find.text(label));
      final spath = t.hitTestOnBinding(sr.center).path.map((e) => e.target).toList();
      expect(spath.contains(swRender) || spath.contains(swLabelRender), isTrue,
          reason: '$label نفسه في مسار الإصابة');
    }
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
    // خيارات فعلية لا مجرد وجود شيت: المعاينة وزرّا الحفظ/المشاركة يُوصل إليهما عند ×2
    expect(find.text('معاينة التقرير قبل الحفظ'), findsOneWidget);
    final scrollable = find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable));
    // بلا حساب: زر السجل مخفي بالتصميم (مغطى باختبار 19.4) — نثبت زر الـPDF
    for (final label in ['احفظ أو شارك PDF']) {
      final f = find.text(label);
      if (scrollable.evaluate().isNotEmpty) {
        await t.dragUntilVisible(f, scrollable.first, const Offset(0, -250));
        await t.pumpAndSettle();
      }
      final r = t.getRect(f);
      expect(r.top >= 0 && r.bottom <= 640, isTrue, reason: '$label داخل الشاشة: $r');
    }
  });

  testWidgets('x2: سجل الزكاة — السجلات تُقرأ وتُمرَّر، والسجل المحفوظ يفتح بلا overflow', (t) async {
    _x2SmallScreen(t);
    final db = PortfolioDb.openAt(':memory:');
    db.insertZakatRecord(_rec('r1', '100', DateTime.utc(2026, 11, 22, 12)));
    db.insertZakatRecord(_rec('r2', '20', DateTime.utc(2026, 10, 3, 12)));
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
      ],
      child: _frame(const Align(alignment: Alignment.bottomCenter, child: ZakatHistorySheet())),
    ));
    await t.pumpAndSettle();
    expect(find.text('سجل الزكاة'), findsOneWidget);
    // سجلان حاضران/يُوصل إليهما بالتمرير داخل الشاشة
    final scrollable = find.descendant(of: find.byType(ZakatHistorySheet), matching: find.byType(Scrollable));
    if (scrollable.evaluate().isNotEmpty) {
      await t.drag(scrollable.first, const Offset(0, -300));
      await t.pumpAndSettle();
    }
    // حوار مسح السجل عند ×2: زرّا «لأ»/«احذف» داخل الشاشة و«لأ» تُغلق بلا مسح
    final delIcon = find.descendant(of: find.byType(ZakatHistorySheet), matching: find.byIcon(Icons.delete_outline)).first;
    await t.ensureVisible(delIcon);
    await t.pumpAndSettle();
    await t.tap(delIcon);
    await t.pumpAndSettle();
    expect(find.text('تحذف السجل؟'), findsOneWidget, reason: 'حوار مسح السجل ظهر عند ×2');
    for (final label in ['لأ', 'احذف']) {
      final r = t.getRect(find.text(label));
      expect(r.top >= 0 && r.bottom <= 640 && r.left >= 0 && r.right <= 360, isTrue,
          reason: '$label داخل الإطار: $r');
    }
    await t.tap(find.text('لأ'));
    await t.pumpAndSettle();
    expect(find.text('تحذف السجل؟'), findsNothing, reason: '«لأ» أغلق حوار المسح');
    expect(find.text('سجل الزكاة'), findsOneWidget, reason: 'السجل باقٍ بعد «لأ»');
    // فتح أول سجل: المعاينة المحفوظة تظهر بلا overflow
    final first = find.textContaining('الزكاة المستحقة').first;
    await t.ensureVisible(first);
    await t.pumpAndSettle();
    await t.tap(first);
    await t.pumpAndSettle();
    expect(find.byType(SavedRecordView), findsOneWidget, reason: 'السجل المحفوظ فُتح عند ×2');
  });

  testWidgets('x2: المحفظة — تفاصيل القطعة وقائمة الإجراءات وحوار المسح يُوصل إليها بلا overflow', (t) async {
    _x2SmallScreen(t);
    final db = PortfolioDb.openAt(':memory:');
    db.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.parse('500'),
      boughtAt: DateTime.utc(2026, 10, 1),
      note: 'شبكة',
    ));
    await t.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
        spotProviderProvider.overrideWithValue(MockProvider()),
      ],
      child: _frame(const WalletHome()),
    ));
    await t.pumpAndSettle();
    // عند ×2 الرأس يملأ الشاشة والصفوف تُبنى كسولًا: مرّر لبناء صف القطعة أولًا
    final walletScroll = find.descendant(of: find.byType(WalletHome), matching: find.byType(Scrollable));
    if (find.text('ذهب عيار 21').evaluate().isEmpty && walletScroll.evaluate().isNotEmpty) {
      await t.drag(walletScroll.first, const Offset(0, -400));
      await t.pumpAndSettle();
    }

    // 1) ضغطة على الصف: شيت التفاصيل (ربح/خسارة + ملاحظة) يُوصل لمحتواه
    await t.ensureVisible(find.text('ذهب عيار 21').first);
    await t.pumpAndSettle();
    await t.tap(find.text('ذهب عيار 21').first);
    await t.pumpAndSettle();
    expect(find.text('ملاحظة'), findsOneWidget, reason: 'شيت التفاصيل فُتح عند ×2');
    // ×2: المحتوى يتمرّر — «ملاحظة» يُوصل إليها بالتمرير ثم تكون داخل الشاشة
    await t.ensureVisible(find.text('ملاحظة'));
    await t.pumpAndSettle();
    final noteRect = t.getRect(find.text('ملاحظة'));
    expect(noteRect.bottom <= 640, isTrue, reason: 'محتوى التفاصيل داخل الشاشة بعد التمرير: $noteRect');
    // زر «عدّل» يُوصل إليه بالتمرير ويُضرب فعليًا: شيت التعديل يفتح
    final editBtn = find.widgetWithText(FilledButton, 'عدّل');
    await t.ensureVisible(editBtn);
    await t.pumpAndSettle();
    final editRect = t.getRect(editBtn);
    expect(editRect.bottom <= 640 && editRect.top >= 0, isTrue, reason: 'زر عدّل داخل الشاشة بعد التمرير: $editRect');
    await t.tap(editBtn);
    await t.pumpAndSettle();
    expect(find.text('عدّل القطعة'), findsOneWidget, reason: 'ضغطة زر عدّل فتحت شيت التعديل عند ×2');
    // إغلاق شيت التعديل بمسار المستخدم الحقيقي عند ×2: الشيت ملء الشاشة (isScrollControlled
    // ومحتواه أطول من 640)، فلا حاجز مرئي للنقر، ورجوع النظام (زر/إيماءة الرجوع) يغلقه
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('عدّل القطعة'), findsNothing, reason: 'شيت التعديل أُغلق برجوع النظام (مسار المستخدم)');

    // 2) ضغطة مطولة: قائمة الإجراءات — «امسح» يُوصل إليه ويُضرب
    await t.longPress(find.text('ذهب عيار 21').first);
    await t.pumpAndSettle();
    final del = find.text('امسح');
    expect(del, findsOneWidget, reason: 'قائمة الإجراءات فُتحت عند ×2');
    final dr = t.getRect(del);
    expect(dr.bottom <= 640, isTrue, reason: 'زر امسح داخل الشاشة: $dr');
    await t.tap(del);
    await t.pumpAndSettle();

    // 3) حوار التأكيد: الزران داخل الشاشة و«لأ» يُغلق
    expect(find.text('متأكد تمسح القطعة دي؟'), findsOneWidget, reason: 'حوار المسح ظهر عند ×2');
    for (final label in ['لأ', 'امسح']) {
      final r = t.getRect(find.text(label).last);
      expect(r.top >= 0 && r.bottom <= 640 && r.left >= 0 && r.right <= 360, isTrue,
          reason: '$label داخل الإطار: $r');
    }
    await t.tap(find.text('لأ'));
    await t.pumpAndSettle();
    expect(find.text('متأكد تمسح القطعة دي؟'), findsNothing, reason: '«لأ» أغلق الحوار');
    expect(t.takeException(), isNull);
  });
}
