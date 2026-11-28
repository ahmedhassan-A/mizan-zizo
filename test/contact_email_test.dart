import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:mizan/src/core/contact.dart';
import 'package:mizan/src/features/legal/legal_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

void main() {
  test('support email is the approved address and the mailto targets it', () {
    expect(kSupportEmail, 'mizan.gold.support@gmail.com');
    expect(supportMailto.scheme, 'mailto');
    expect(supportMailto.path, kSupportEmail);
  });

  for (final k in LegalKind.values) {
    testWidgets('legal ${k.name} shows the contact email and taps launch mailto', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: LegalScreen(kind: k)),
      ));
      await t.scrollUntilVisible(find.byKey(const ValueKey('legal-contact-email')), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text(kSupportEmail), findsOneWidget);
    });
  }

  testWidgets('openSupportEmail: launches mailto when a mail app exists, copies when not', (t) async {
    String? clip;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') clip = (c.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) { ctx = c; return const SizedBox(); }))));

    Uri? seen;
    await openSupportEmail(ctx, launcher: (u) async { seen = u; return true; });
    expect(seen?.scheme, 'mailto');
    expect(seen?.path, kSupportEmail);
    expect(clip, isNull);

    await openSupportEmail(ctx, launcher: (u) async => false);
    await t.pump();
    expect(clip, kSupportEmail);
    expect(find.byType(SnackBar), findsOneWidget);

    clip = null;
    await openSupportEmail(ctx, launcher: (u) async => throw PlatformException(code: 'x'));
    await t.pump();
    expect(clip, kSupportEmail);
  });
}
