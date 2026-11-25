import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/features/admin/admin_status_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

void main() {
  testWidgets('لوحة المالك تعرض بيانات الجهاز وعلم إرسال الإشعارات (مقفول)', (t) async {
    t.view.physicalSize = const Size(800, 5000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: const AdminStatusScreen()),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('البيانات على الجهاز', skipOffstage: false), findsOneWidget);
    expect(find.text('تنبيهات غير مقروءة', skipOffstage: false), findsOneWidget);
    expect(find.text('إرسال الإشعارات', skipOffstage: false), findsOneWidget);
  });

  testWidgets('الأعداد حقيقية من قاعدة الجهاز: شنطتان، 5 تنبيهات منها 3 غير مقروءة', (t) async {
    t.view.physicalSize = const Size(800, 5000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    for (final id in ['b1', 'b2']) {
      db.upsert(Bag(
        id: id,
        assetCode: 'GOLD_21',
        weightGrams: Decimal.parse('10'),
        paidEgpPerGram: Decimal.parse('3000'),
        makingPaidEgp: Decimal.zero,
        boughtAt: DateTime.utc(2026, 10, 1),
        note: '',
      ));
    }
    final events = [
      for (var i = 0; i < 5; i++)
        AlertEvent(id: 'e$i', alertId: 'a', priceEgp: Decimal.parse('1'), firedAt: DateTime.utc(2026, 11, 1), read: i >= 3),
    ];
    await t.pumpWidget(ProviderScope(
      overrides: [
        portfolioDbProvider.overrideWith((ref) async => db),
        alertEventsProvider.overrideWith((ref) async => events),
      ],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: const AdminStatusScreen()),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('2', skipOffstage: false), findsOneWidget, reason: 'bags');
    expect(find.text('5', skipOffstage: false), findsOneWidget, reason: 'fired');
    expect(find.text('3', skipOffstage: false), findsOneWidget, reason: 'unread');
  });
}
