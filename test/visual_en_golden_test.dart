import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/legal/legal_screen.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/features/zakat/zakat_pdf_sheet.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/flutter_paths.dart';

Future<void> _fonts() async {
  final l = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['Regular', 'Medium', 'SemiBold']) {
    l.addFont(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await l.load();
  final m = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await m.load();
}

/// التقاطات بكسل إنجليزية موثقة: معاينة ورقة الزكاة في مسار «قيد المراجعة» بعد إصلاح
/// فيض الصف (209px)، وشاشتا الشروط والخصوصية في الوضع الإنجليزي (الأصل العربي القانوني
/// معروض مع تنويه المراجعة — قيد المحتوى معروف).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(_fonts);

  Widget enFrame(Widget child) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('en'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('en'), Locale('ar')],
        home: child,
      );

  testWidgets('zakat_preview_en_underreview', (tester) async {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final inputs = ZakatInputs(
        goldGramsByKarat: {24: Decimal.parse('100')},
        silverGramsByPurity: {925: Decimal.parse('200')},
        cashEgp: Decimal.parse('50000'));
    final result = ZakatEngine().compute(inputs,
        gold24GramPriceEgp: Decimal.parse('4000'),
        goldGramPriceByKarat: {24: Decimal.parse('4000')},
        silverGramPriceByPurity: {925: Decimal.parse('46')});
    expect(result.hasExcludedWealthNote, isTrue);
    final data = buildZakatReportData(
        inputs: inputs,
        result: result,
        format: MizanFormat(MizanNumerals.latn),
        stamp: SourceStamp.global,
        capturedAt: DateTime.utc(2026, 11, 22, 12, 30),
        date: DateTime.utc(2026, 11, 22));
    await tester.pumpWidget(ProviderScope(
      child: enFrame(Scaffold(body: SingleChildScrollView(child: Padding(
          padding: const EdgeInsets.all(16), child: ZakatPaperPreview(data: data))))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Under review - the calculation is not final'), findsWidgets);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/zakat_preview_en_underreview.png'));
  });

  for (final (kind, name) in [(LegalKind.terms, 'terms'), (LegalKind.privacy, 'privacy')]) {
    testWidgets('legal_en_$name', (tester) async {
      UiLang.english = true;
      addTearDown(() => UiLang.english = false);
      tester.view.physicalSize = const Size(780, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(child: enFrame(LegalScreen(kind: kind))));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('legal-translation-caveat')), findsOneWidget);
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/legal_en_$name.png'));
    });
  }
}
