import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/intro/launch_intro.dart';
import 'package:mizan/src/features/widgets/mizan_segmented.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/theme/app_theme.dart';

/// تدقيق تقليل الحركة لكل أسطح الحركة في التطبيق (12.5):
/// الشريط المموّج، المقسّم، وافتتاحية الإطلاق. شاشة الدخول لها اختبارها الخاص
/// (login_reduce_motion_test). النمط: نفس المكوّن بلا/مع تقليل الحركة،
/// فنثبت أن الربط فعلي (صفر ليس ثابتًا دائمًا).
Widget _app(Widget child, {required bool reduce}) => MaterialApp(
      theme: MizanTheme.dark(),
      builder: (c, ch) => MediaQuery(
        data: MediaQuery.of(c).copyWith(disableAnimations: reduce),
        child: ch!,
      ),
      home: Directionality(textDirection: TextDirection.rtl, child: child),
    );

void main() {
  testWidgets('WaveNav: كل مدد الحركة صفر عند تقليل الحركة، وغير صفر بدونه', (t) async {
    for (final reduce in [true, false]) {
      await t.pumpWidget(_app(
        Scaffold(body: WaveNav(currentIndex: 0, onTap: (_) {})),
        reduce: reduce,
      ));
      await t.pump(const Duration(milliseconds: 100));
      final nav = find.byType(WaveNav);
      for (final type in [AnimatedPositioned, AnimatedSlide, AnimatedScale, AnimatedDefaultTextStyle]) {
        for (final e in find.descendant(of: nav, matching: find.byType(type)).evaluate()) {
          final d = (e.widget as dynamic).duration as Duration;
          expect(d == Duration.zero, reduce,
              reason: '$type duration=$d reduce=$reduce');
        }
      }
      for (final e in find.descendant(of: nav, matching: find.byType(TweenAnimationBuilder<double>)).evaluate()) {
        final d = (e.widget as TweenAnimationBuilder<double>).duration;
        expect(d == Duration.zero, reduce, reason: 'TweenAnimationBuilder duration=$d reduce=$reduce');
      }
      // تأكد أن الحالات غير الصفرية موجودة فعلًا (الفحص ليس فارغًا)
      if (!reduce) {
        expect(find.descendant(of: nav, matching: find.byType(AnimatedPositioned)), findsWidgets);
      }
    }
  });

  testWidgets('MizanSegmented: مدة المحاذاة صفر عند تقليل الحركة', (t) async {
    for (final reduce in [true, false]) {
      await t.pumpWidget(_app(
        Scaffold(body: MizanSegmented<String>(
          options: const ['a', 'b'],
          labels: const ['أ', 'ب'],
          selected: 'a',
          onChanged: (_) {},
        )),
        reduce: reduce,
      ));
      final align = t.widget<AnimatedAlign>(find.descendant(
          of: find.byKey(const Key('mizan-segmented')), matching: find.byType(AnimatedAlign)));
      expect(align.duration == Duration.zero, reduce, reason: 'reduce=$reduce');
    }
  });

  testWidgets('LaunchIntro: يُنهي فورًا مع تقليل الحركة، ويكمل مدته بدونه', (t) async {
    var done = false;
    await t.pumpWidget(_app(LaunchIntro(key: ValueKey('reduce'), onDone: () => done = true), reduce: true));
    await t.pump(); // إطار ما بعد البناء
    expect(done, isTrue, reason: 'reduce: يتخطى قبل أي إطار متحرك');

    done = false;
    await t.pumpWidget(_app(LaunchIntro(key: ValueKey('motion'), onDone: () => done = true), reduce: false));
    await t.pump(const Duration(milliseconds: 300));
    expect(done, isFalse, reason: 'بدون تقليل: ما زال يتحرك');
    // يكمل المدة: عند اكتمال الحركة يجب أن يكون إطار مُجدول بالفعل بفعل
    // scheduleFrame الصريح — addPostFrameCallback وحده لا يجدول شيئًا، وهذا
    // الفحص يميّز الإصلاح (يفشل لو حُذف السطر) قبل أي pump قسري آخر.
    await t.pump(const Duration(milliseconds: 2400));
    expect(t.binding.hasScheduledFrame, isTrue,
        reason: 'scheduleFrame في _finish هو ما يجدول إطار onDone');
    await t.pump();
    expect(done, isTrue, reason: 'بدون تقليل: ينتهي بعد مدته');
  });
}
