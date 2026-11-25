import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/features/legal/legal_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

void main() {
  for (final k in LegalKind.values) {
    testWidgets('7.12: ${k.name} يذكر مصادر الأسعار الفعلية ولا ينسب مصدرًا غير مستخدم', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: LegalScreen(kind: k)),
      ));
      final txt = t.widget<Text>(find.byKey(const ValueKey('legal-sources'))).data!;
      expect(txt, contains('gold-api.com'));
      expect(txt, contains('Frankfurter'));
      expect(txt, isNot(contains('ExchangeRate')));
      expect(find.text('الأسعار استرشادية وقد تختلف عن أسعار المحلات.'), findsOneWidget);
    });
  }

  // Reviewer 151: the Arabic legal draft sentences are defined once and shared by the Arabic page
  // and the English-mode Arabic reference card. Exact words are pinned here so any drift or
  // accidental wording change fails.
  const d = 'النص القانوني الكامل لسه ماتعتمدش. الصفحة دي مسودة مبدئية.';
  const n = 'الأسعار استرشادية وقد تختلف عن أسعار المحلات.';
  const l = 'أسعار الصاغة المحلية مش من مصدر مرخص، فكل أرقام الشراء والبيع تقديرية.';
  for (final k in LegalKind.values) {
    testWidgets('legal ${k.name}: Arabic page and English reference card share exact Arabic sentences', (t) async {
      addTearDown(() => UiLang.english = false);
      UiLang.english = false;
      await t.pumpWidget(MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: LegalScreen(kind: k)),
      ));
      expect(find.text(d), findsOneWidget);
      expect(find.text(n), findsOneWidget);
      expect(t.widget<Text>(find.byKey(const ValueKey('legal-sources'))).data!.endsWith(l), isTrue);
      UiLang.english = true;
      await t.pumpWidget(MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.ltr, child: LegalScreen(kind: k)),
      ));
      await t.pump();
      expect(find.text('$d\n$n\n$l'), findsOneWidget,
          reason: 'English-mode reference card must be exactly the three Arabic sentences');
      expect(find.byKey(const Key('legal-translation-caveat')), findsOneWidget);
    });
  }
}
