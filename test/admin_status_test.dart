import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/features/admin/admin_status_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';

Widget _host() => ProviderScope(
      child: MaterialApp(
        theme: MizanTheme.dark(),
        home: Directionality(textDirection: TextDirection.rtl, child: const AdminStatusScreen()),
      ),
    );

void main() {
  test('لوحة المالك مخفية افتراضيًّا', () {
    expect(ProviderContainer().read(adminAccessProvider), isFalse);
  });

  testWidgets('تعرض حالة الأسعار الفعلية بلا سجلات خادم مخترعة', (t) async {
    t.view.physicalSize = const Size(800, 4000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(_host());
    await t.pumpAndSettle();
    expect(find.text('حالة المصادر'), findsOneWidget);
    expect(find.text('تجريبي (مش سوق حقيقي)', skipOffstage: false), findsOneWidget, reason: 'المزود الافتراضي وهمي ويُقال صراحة');
    expect(find.text('ذهب عيار 21', skipOffstage: false), findsOneWidget);
    expect(find.textContaining('مفيش سجلات سيرفر', skipOffstage: false), findsOneWidget);
    expect(find.text('مقفول في البناء ده', skipOffstage: false), findsOneWidget);
  });
}
