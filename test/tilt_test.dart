import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/home/ingot_illustration.dart';
import 'package:mizan/src/theme/tilt.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _host(Widget child, {double scale = 1.0, bool reduce = false, TextDirection dir = TextDirection.ltr}) =>
    MaterialApp(
      home: Directionality(
        textDirection: dir,
        child: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale), disableAnimations: reduce),
          child: Scaffold(backgroundColor: const Color(0xFF14110C), body: Center(child: child)),
        ),
      ),
    );

const _coins = MizanCoinsMark(size: 96, reflect: true);

void main() {
  final t = MizanTilt.instance;
  late StreamController<List<double>> ctl;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    t.resetForTest();
    ctl = StreamController<List<double>>.broadcast();
    t.source = () => ctl.stream;
  });
  tearDown(() async {
    t.resetForTest();
    await ctl.close();
  });

  test('filter: steady phone gives zero, a lean gives a clamped signed offset', () {
    var ms = 0;
    t.clock = () => DateTime.fromMillisecondsSinceEpoch(1000000 + (ms += 100));
    for (var i = 0; i < 20; i++) {
      t.feed([0, 6, 7]);
    }
    expect(t.offset.value, Offset.zero);
    for (var i = 0; i < 40; i++) {
      t.feed([9.8, 6, 0]);
    }
    expect(t.offset.value.dx, closeTo(1.0, 0.1));
    expect(t.offset.value.dx, lessThanOrEqualTo(1.0));
    expect(t.offset.value.dy.abs(), lessThan(0.1));
    // الرعشة الصغيرة داخل المنطقة الميتة لا تنشر شيئًا
    final held = t.offset.value;
    t.feed([double.nan, 1, 1]);
    t.feed([1]);
    expect(t.offset.value, held);
    expect(t.offset.value.dx.isFinite, isTrue);
  });

  testWidgets('no sensor movement: widget tree has no transform (same as before)', (tester) async {
    await tester.pumpWidget(_host(_coins));
    expect(find.byKey(const ValueKey('mizan-tilt-fx')), findsNothing);
    expect(t.listening, isTrue);
  });

  testWidgets('a tilt reading adds a perspective transform and sheen', (tester) async {
    await tester.pumpWidget(_host(_coins));
    for (var i = 0; i < 30; i++) {
      t.feed([0, 6, 7]);
    }
    for (var i = 0; i < 30; i++) {
      t.feed([8, 6, 7]);
    }
    await tester.pump();
    expect(find.byKey(const ValueKey('mizan-tilt-fx')), findsOneWidget);
    final tr = tester.widget<Transform>(find
        .descendant(of: find.byKey(const ValueKey('mizan-tilt-fx')), matching: find.byType(Transform))
        .first);
    expect(tr.transform.getRow(3).z, greaterThan(0));
  });

  testWidgets('reduced motion, x2 text and the off switch never listen', (tester) async {
    await tester.pumpWidget(_host(_coins, reduce: true));
    expect(t.listening, isFalse);
    await tester.pumpWidget(_host(_coins, scale: 2.0));
    expect(t.listening, isFalse);
    await tester.pumpWidget(_host(_coins));
    expect(t.listening, isTrue);
    await t.setEnabled(false);
    await tester.pump();
    expect(t.listening, isFalse);
    await t.setEnabled(true);
    await tester.pump();
    expect(t.listening, isTrue);
  });

  testWidgets('leaving the screen closes the sensor; background pauses it', (tester) async {
    await tester.pumpWidget(_host(_coins));
    expect(t.listening, isTrue);
    t.setForeground(false);
    expect(t.listening, isFalse);
    t.setForeground(true);
    expect(t.listening, isTrue);
    await tester.pumpWidget(_host(const SizedBox()));
    expect(t.listening, isFalse);
  });

  testWidgets('sensor error or missing sensor is a silent no-op', (tester) async {
    t.source = () => Stream<List<double>>.error(Exception('no sensor'));
    await tester.pumpWidget(_host(_coins));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(t.offset.value, Offset.zero);
  });

  testWidgets('RTL mirrors the horizontal tilt', (tester) async {
    Future<Matrix4> m(TextDirection d) async {
      t.resetForTest();
      t.source = () => ctl.stream;
      await tester.pumpWidget(_host(const SizedBox(), dir: d));
      await tester.pumpWidget(_host(_coins, dir: d));
      for (var i = 0; i < 30; i++) {
        t.feed([0, 6, 7]);
      }
      for (var i = 0; i < 30; i++) {
        t.feed([8, 6, 7]);
      }
      await tester.pump();
      return tester
          .widget<Transform>(find.descendant(of: find.byKey(const ValueKey('mizan-tilt-fx')), matching: find.byType(Transform)).first)
          .transform
          .clone();
    }
    final l = await m(TextDirection.ltr);
    final r = await m(TextDirection.rtl);
    expect(l.getRow(0).z * r.getRow(0).z, lessThan(0));
  });

  testWidgets('frame sequence: tilt left, rest, tilt right', (tester) async {
    await tester.runAsync(() async {});
    Widget frame(double dx) => MizanTiltLayer(
          previewOffset: Offset(dx, 0),
          child: const Column(mainAxisSize: MainAxisSize.min, children: [
            MizanCoinsMark(size: 96),
            MizanIngotMark(size: 72),
          ]),
        );
    await tester.binding.setSurfaceSize(const Size(720, 300));
    await tester.pumpWidget(_host(Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [frame(-1), frame(0), frame(1)],
    )));
    await tester.runAsync(() async {
      final ctx = tester.element(find.byType(Row));
      await precacheImage(const AssetImage('assets/3d/coins.png'), ctx);
      await precacheImage(const AssetImage('assets/3d/ingots.png'), ctx);
    });
    await tester.pump();
    await expectLater(find.byType(Row), matchesGoldenFile('goldens/tilt_sequence.png'));
    await tester.binding.setSurfaceSize(null);
  });
}

