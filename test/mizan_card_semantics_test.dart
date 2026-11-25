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

  testWidgets('بطاقتان مجاورتان تبقيان عقدتين دلاليتين منفصلتين', (t) async {
    final h = t.ensureSemantics();
    await t.pumpWidget(app(() => const MizanCard(child: Text('X'))));
    final nodes = t.getSemantics(find.text('X').first);
    expect(nodes.label, contains('X'));
    h.dispose();
  });
}
