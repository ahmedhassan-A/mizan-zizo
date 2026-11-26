import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/features/home/ingot_illustration.dart';

Widget _host(Widget child, {double scale = 1.0}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Scaffold(body: Center(child: child)),
      ),
    );

void main() {
  test('nameForAsset: known codes map, unknown codes and the gold ounce return null', () {
    expect(Mizan3dIcon.nameForAsset('GOLD_24'), 'bar24');
    expect(Mizan3dIcon.nameForAsset('GOLD_21'), 'bar24');
    expect(Mizan3dIcon.nameForAsset('GOLD_18'), 'bar18');
    expect(Mizan3dIcon.nameForAsset('GOLD_14'), 'bar18');
    expect(Mizan3dIcon.nameForAsset('GOLD_POUND'), 'pound');
    expect(Mizan3dIcon.nameForAsset('GOLD_OUNCE'), isNull);
    expect(Mizan3dIcon.nameForAsset('SILVER_999'), 'silver');
    expect(Mizan3dIcon.nameForAsset('USD'), 'dollar');
    expect(Mizan3dIcon.nameForAsset('EUR'), isNull);
    expect(Mizan3dIcon.nameForAsset('NOT_A_CODE'), isNull);
  });

  test('assets/3d holds exactly the listed PNGs and pubspec declares the folder', () {
    const expected = {
      'bar18.png', 'bar24.png', 'bell.png', 'coin1.png', 'coins.png',
      'crescent.png', 'dollar.png', 'gear.png', 'ingots.png', 'lock.png', 'pound.png',
      'scale.png', 'silver.png', 'target.png',
    };
    final names = Directory('assets/3d').listSync().map((e) => e.uri.pathSegments.last).toSet();
    expect(names, expected);
    expect(File('pubspec.yaml').readAsStringSync(), contains('- assets/3d/'));
  });

  testWidgets('loading frame (no precache) shows the fallback and reserves the size', (tester) async {
    await tester.pumpWidget(_host(const Mizan3dIcon(
      name: 'bar24',
      size: 32,
      fallback: SizedBox(key: Key('fb'), width: 32, height: 32),
    )));
    expect(find.byKey(const Key('fb')), findsOneWidget);
    expect(tester.getSize(find.byType(Mizan3dIcon)), const Size(32, 32));
  });

  testWidgets('missing asset falls back instead of throwing', (tester) async {
    await tester.pumpWidget(_host(const Mizan3dIcon(
      name: 'does_not_exist',
      size: 32,
      fallback: Icon(Icons.notifications_outlined, key: Key('fb')),
    )));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.byKey(const Key('fb')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('x2 text: icon takes no space by default, or shows the old icon when given', (tester) async {
    await tester.pumpWidget(_host(const Mizan3dIcon(name: 'bar24', size: 32, fallback: SizedBox(width: 32, height: 32)), scale: 2.0));
    expect(find.byType(Image), findsNothing);
    expect(tester.getSize(find.byType(Mizan3dIcon)), Size.zero);

    await tester.pumpWidget(_host(
      const Mizan3dIcon(
        name: 'bell',
        size: 28,
        fallback: SizedBox(width: 28, height: 28),
        scaledFallback: Icon(Icons.notifications_outlined, key: Key('old')),
      ),
      scale: 2.0,
    ));
    expect(find.byKey(const Key('old')), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('coins mark: x2 uses the fallback, and the default fallback is empty', (tester) async {
    await tester.pumpWidget(_host(const MizanCoinsMark(), scale: 2.0));
    expect(find.byType(Image), findsNothing);
    await tester.pumpWidget(_host(const MizanCoinsMark(fallback: Icon(Icons.add, key: Key('old'))), scale: 2.0));
    expect(find.byKey(const Key('old')), findsOneWidget);
  });
}
