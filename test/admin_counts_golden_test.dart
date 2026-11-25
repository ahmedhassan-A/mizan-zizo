import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/admin/admin_status_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/admin_data.dart';
import 'support/flutter_paths.dart';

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

/// أعداد كبيرة (آلاف) على شاشة ضيقة 320dp وخط مكبّر: الصفوف عمودية فلا تحتاج عرضًا،
/// والتحقق بالبكسل (golden) + بالقيمة المعنونة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(_fonts);
  for (final s in [1.0, 2.0]) {
    final tag = s == 1.0 ? 'x1' : 'x2';
    testWidgets('admin counts high narrow $tag', (t) async {
      t.view.physicalSize = const Size(640, 4200);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      final db = seedDb(bags: 1234, sales: 1500, goals: 12);
      addTearDown(db.close);
      await t.pumpWidget(ProviderScope(
        overrides: [
          portfolioDbProvider.overrideWith((ref) async => db),
          alertEventsProvider.overrideWith((ref) async => seedEvents(fired: 12345, unread: 9876)),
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
      expect({
        for (final l in ['الشنط', 'المبيعات', 'الأهداف', 'تنبيهات اتفعّلت', 'تنبيهات غير مقروءة']) l: valueOfRow(t, l)
      }, {'الشنط': '1234', 'المبيعات': '1500', 'الأهداف': '12', 'تنبيهات اتفعّلت': '12345', 'تنبيهات غير مقروءة': '9876'});
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/admin_counts_high_narrow_$tag.png'));
    });
  }
}
