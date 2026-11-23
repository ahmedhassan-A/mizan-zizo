import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
}
