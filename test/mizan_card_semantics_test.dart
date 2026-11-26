import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/theme/app_theme.dart';

// MizanCard يعوّض Card: يجب أن يبقى تجميعًا دلاليًا (container) كي لا تختلط عناصر البطاقات عند قارئ الشاشة.
void main() {
  Widget app(Widget Function() card) =>
      MaterialApp(theme: MizanTheme.dark(), home: Scaffold(body: Column(children: [card(), card()])));

  testWidgets('MizanCard و Card كلاهما container دلالي بنفس الشكل', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(app(() => const MizanCard(child: Text('A'))));
    final mizan = find.ancestor(of: find.text('A').first, matching: find.byType(Semantics));
    var containers = 0;
    for (final e in mizan.evaluate()) {
      final w = e.widget as Semantics;
      if (w.container) containers++;
    }
    expect(containers, greaterThan(0), reason: 'MizanCard container semantics');
    // نفس العدد الذي ينتجه Card الأصلي حول النص نفسه.
    await t.pumpWidget(app(() => const Card(child: Text('A'))));
    final card = find.ancestor(of: find.text('A').first, matching: find.byType(Semantics));
    var cardContainers = 0;
    for (final e in card.evaluate()) {
      if ((e.widget as Semantics).container) cardContainers++;
    }
    expect(containers, cardContainers, reason: 'نفس عدد حاويات الدلالة الأصلية');
    h.dispose();
  });

  testWidgets('بطاقتان مجاورتان: لكل بطاقة حاوية دلالية خاصة لا تبتلع نص الأخرى', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(MaterialApp(
      theme: MizanTheme.dark(),
      home: const Scaffold(
        body: Column(children: [MizanCard(child: Text('X')), MizanCard(child: Text('Y'))]),
      ),
    ));
    Semantics? containerOf(Finder text) {
      for (final e in find.ancestor(of: text, matching: find.byType(Semantics)).evaluate()) {
        final w = e.widget as Semantics;
        if (w.container) return w;
      }
      return null;
    }

    final cx = containerOf(find.text('X'));
    final cy = containerOf(find.text('Y'));
    expect(cx, isNotNull, reason: 'card X has a semantics container');
    expect(cy, isNotNull, reason: 'card Y has a semantics container');
    expect(identical(cx, cy), isFalse, reason: 'each card keeps its own container, not a merged one');
    expect(find.descendant(of: find.byWidget(cx!), matching: find.text('Y')), findsNothing,
        reason: "card X's container must not swallow card Y's text");
    expect(find.descendant(of: find.byWidget(cy!), matching: find.text('X')), findsNothing,
        reason: "card Y's container must not swallow card X's text");
    h.dispose();
  });
}
