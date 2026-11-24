import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/widgets/mizan_segmented.dart';

Widget host({required TextDirection dir, bool reduce = false, double scale = 1, required ValueNotifier<int> sel}) => MaterialApp(
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: reduce, textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: dir, child: child!),
      ),
      home: Scaffold(
        body: ValueListenableBuilder<int>(
          valueListenable: sel,
          builder: (_, v, __) => MizanSegmented<int>(options: const [0, 1, 2], labels: const ['A', 'B', 'C'], selected: v, onChanged: (x) => sel.value = x),
        ),
      ),
    );

void main() {
  testWidgets('pill slides over frames, ends under the tapped option (LTR)', (t) async {
    final sel = ValueNotifier(0);
    await t.pumpWidget(host(dir: TextDirection.ltr, sel: sel));
    final pill = find.byKey(const Key('mizan-segmented-pill'));
    final x0 = t.getCenter(pill).dx;
    await t.tap(find.text('C'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    final xm = t.getCenter(pill).dx;
    await t.pumpAndSettle();
    final x2 = t.getCenter(pill).dx;
    expect(xm, greaterThan(x0));
    expect(xm, lessThan(x2)); // a real intermediate frame, not a jump
    expect((x2 - t.getCenter(find.text('C')).dx).abs(), lessThan(1));
  });
  testWidgets('RTL: first option sits at the start (right) side', (t) async {
    final sel = ValueNotifier(0);
    await t.pumpWidget(host(dir: TextDirection.rtl, sel: sel));
    expect(t.getCenter(find.text('A')).dx, greaterThan(t.getCenter(find.text('C')).dx));
    expect((t.getCenter(find.byKey(const Key('mizan-segmented-pill'))).dx - t.getCenter(find.text('A')).dx).abs(), lessThan(1));
  });
  testWidgets('reduced motion: pill jumps in one frame', (t) async {
    final sel = ValueNotifier(0);
    await t.pumpWidget(host(dir: TextDirection.ltr, reduce: true, sel: sel));
    await t.tap(find.text('C'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 1));
    expect((t.getCenter(find.byKey(const Key('mizan-segmented-pill'))).dx - t.getCenter(find.text('C')).dx).abs(), lessThan(1));
  });
  testWidgets('semantics: selected button flag and 2x text no overflow', (t) async {
    final sel = ValueNotifier(1);
    await t.pumpWidget(host(dir: TextDirection.ltr, scale: 2, sel: sel));
    expect(t.takeException(), isNull);
    expect(t.getSemantics(find.text('B')).hasFlag(SemanticsFlag.isSelected), isTrue);
  });
}
