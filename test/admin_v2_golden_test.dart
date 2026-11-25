import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/gold_ohlc.dart';
import 'package:mizan/src/features/admin/admin_status_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/portfolio_providers.dart';

import 'support/admin_data.dart';
import 'support/flutter_paths.dart';

class _Src implements GoldOhlcSource {
  @override
  Future<List<GoldOhlcDay>> recent(int days) async => [
        for (var i = 0; i < 3; i++)
          GoldOhlcDay(
            day: DateTime.utc(2026, 11, 21 + i),
            open: Decimal.parse('3500'),
            high: Decimal.parse('3600'),
            low: Decimal.parse('3490'),
            close: Decimal.parse('3550'),
          ),
      ];
}

Future<void> _fonts() async {
  final l = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['Regular', 'Medium', 'SemiBold']) {
    l.addFont(File('assets/fonts/IBMPlexSansArabic-$f.ttf').readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await l.load();
  final m = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await m.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(_fonts);
  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    for (final bottom in [false, true]) {
      testWidgets('admin v2 $tag ${bottom ? 'bottom' : 'top'}', (t) async {
        t.view.physicalSize = const Size(780, 1688);
        t.view.devicePixelRatio = 2.0;
        addTearDown(t.view.reset);
        final db = seedDb(bags: 3, sales: 2, goals: 1);
        addTearDown(db.close);
        await t.pumpWidget(ProviderScope(
          overrides: [
            goldOhlcSourceProvider.overrideWithValue(_Src()),
            portfolioDbProvider.overrideWith((ref) async => db),
            alertEventsProvider.overrideWith((ref) async => seedEvents(fired: 5, unread: 4)),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(s)), child: w!),
            theme: MizanTheme.dark(),
            locale: const Locale('ar'),
            home: const Directionality(textDirection: TextDirection.rtl, child: AdminStatusScreen()),
          ),
        ));
        await t.pumpAndSettle();
        if (bottom) {
          await t.drag(find.byType(ListView).first, const Offset(0, -9000));
          await t.pumpAndSettle();
          expect(valueOfRow(t, 'الشنط'), '3');
          expect(valueOfRow(t, 'تنبيهات غير مقروءة'), '4');
        } else {
          expect(find.text('عدد الأيام المسجلة', skipOffstage: false), findsOneWidget);
          expect(valueOfRow(t, 'عدد الأيام المسجلة'), '3');
          expect(find.text('2026-11-23', skipOffstage: false), findsOneWidget);
        }
        await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/admin_v2_${tag}_${bottom ? 'bottom' : 'top'}.png'));
      });
    }
  }
}
