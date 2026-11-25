import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/admin/admin_status_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

import 'support/admin_data.dart';

Widget _host(List overrides) => ProviderScope(
      overrides: [for (final o in overrides) o],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: const AdminStatusScreen()),
      ),
    );

void main() {
  void big(WidgetTester t) {
    t.view.physicalSize = const Size(800, 5000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
  }

  testWidgets('التحميل: كل صفوف بيانات الجهاز تقول «بيتحمّل...»', (t) async {
    big(t);
    await t.pumpWidget(_host(const []));
    await t.pumpAndSettle();
    for (final l in ['الشنط', 'المبيعات', 'الأهداف', 'تنبيهات اتفعّلت', 'تنبيهات غير مقروءة']) {
      expect(valueOfRow(t, l), 'بيتحمّل...', reason: l);
    }
    expect(find.text('إرسال الإشعارات', skipOffstage: false), findsOneWidget);
  });

  testWidgets('أعداد حقيقية في صفوفها: شنط 3، مبيعات 2، أهداف 1، اتفعّلت 5، غير مقروءة 4', (t) async {
    big(t);
    final db = seedDb(bags: 3, sales: 2, goals: 1);
    addTearDown(db.close);
    await t.pumpWidget(_host([
      portfolioDbProvider.overrideWith((ref) async => db),
      alertEventsProvider.overrideWith((ref) async => seedEvents(fired: 5, unread: 4)),
    ]));
    await t.pumpAndSettle();
    expect({
      for (final l in ['الشنط', 'المبيعات', 'الأهداف', 'تنبيهات اتفعّلت', 'تنبيهات غير مقروءة']) l: valueOfRow(t, l)
    }, {'الشنط': '3', 'المبيعات': '2', 'الأهداف': '1', 'تنبيهات اتفعّلت': '5', 'تنبيهات غير مقروءة': '4'});
    expect(valueOfFlag(t, 'إرسال الإشعارات'), 'مقفول');
  });

  testWidgets('فشل القراءة: «القراءة فشلت» في كل صف، لا عدد مخترع', (t) async {
    big(t);
    await t.pumpWidget(_host([
      portfolioDbProvider.overrideWith((ref) async => throw StateError('x')),
      alertEventsProvider.overrideWith((ref) async => throw StateError('y')),
    ]));
    await t.pumpAndSettle();
    for (final l in ['الشنط', 'المبيعات', 'الأهداف', 'تنبيهات اتفعّلت', 'تنبيهات غير مقروءة']) {
      expect(valueOfRow(t, l), 'القراءة فشلت', reason: l);
    }
  });
}
