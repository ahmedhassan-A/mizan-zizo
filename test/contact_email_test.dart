import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/contact.dart';
import 'package:mizan/src/features/legal/legal_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

void main() {
  test('support email is the approved address', () {
    expect(kSupportEmail, 'mizan.gold.support@gmail.com');
  });
  for (final k in LegalKind.values) {
    testWidgets('legal ${k.name} shows the contact email', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: LegalScreen(kind: k)),
      ));
      await t.scrollUntilVisible(find.byKey(const ValueKey('legal-contact-email')), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text(kSupportEmail), findsOneWidget);
    });
  }
}
