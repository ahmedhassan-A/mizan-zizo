import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/features/intro/launch_intro.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// على الجهاز: الحركة لا تبدأ إلا بعد إطارين مرسومين ومهلة قصيرة، فلا تضيع في إطارات الإقلاع الثقيلة.
void main() {
  testWidgets('with the device start delay the animation waits, then runs its full length', (tester) async {
    final saved = LaunchIntro.startDelay;
    LaunchIntro.startDelay = const Duration(milliseconds: 250);
    addTearDown(() => LaunchIntro.startDelay = saved);
    var done = false;
    await tester.pumpWidget(MaterialApp(
      theme: MizanTheme.dark(),
      home: Scaffold(body: LaunchIntro(onDone: () => done = true)),
    ));
    // 1.0 s of pumping: the old behaviour would be 62% through; now it has only just started.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    final early = tester.state<State>(find.byType(LaunchIntro));
    expect(early.mounted, isTrue);
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 800));
    expect(done, isFalse, reason: 'still animating about 0.8 s after the delayed start');
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump();
    expect(done, isTrue);
  });
}
