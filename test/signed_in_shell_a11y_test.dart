import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/app.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/features/widgets/mizan_widgets.dart';
import 'package:mizan/src/nav/wave_nav.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() =>
      const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

class _Unlocked extends LockController {
  @override
  LockState build() => LockState(enabled: false, hasPin: false, isLocked: false);
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async {
    await _fonts();
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => null);
  });


  for (final en in [false, true]) {
    for (final sc in [1.0, 2.0]) {
      testWidgets('signed-in shell 360x720 all tabs en=$en x$sc', (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{'settings.language': en ? 'en' : 'ar'});
        tester.view.physicalSize = const Size(720, 1440);
        tester.view.devicePixelRatio = 2.0;
        tester.platformDispatcher.textScaleFactorTestValue = sc;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final portfolioDb = PortfolioDb.openAt(':memory:');
        // محفظة مأهولة: قطعتان وهدف، فتُختبر قائمة المحفظة بمحتوى حقيقي لا حالة فارغة فقط.
        portfolioDb.upsert(Bag(
          id: 'b1', assetCode: 'GOLD_21', weightGrams: Decimal.parse('50'),
          paidEgpPerGram: Decimal.parse('3000'), makingPaidEgp: Decimal.parse('500'),
          boughtAt: DateTime.utc(2026, 10, 1), note: 'شبكة',
        ));
        portfolioDb.upsert(Bag(
          id: 'b2', assetCode: 'GOLD_18', weightGrams: Decimal.parse('21.5'),
          paidEgpPerGram: Decimal.parse('2100'), boughtAt: DateTime.utc(2026, 9, 15),
        ));
        portfolioDb.upsertGoal(Goal(id: 'g1', metal: 'GOLD', targetGrams: Decimal.parse('100'), name: 'جهاز'));
        final alertsDb = AlertsDb.openAt(':memory:');
        // تنبيهات مأهولة: ٦ قواعد تفيض عند x2، فتُختبر قائمة التنبيهات (builder) بمحتوى حقيقي.
        final seedAssets = ['GOLD_21', 'GOLD_18', 'GOLD_24', 'SILVER_999', 'GOLD_14', 'SILVER_925'];
        for (var i = 0; i < seedAssets.length; i++) {
          alertsDb.upsertRule(AlertRule(
            id: 'sa$i',
            assetCode: seedAssets[i],
            kind: i.isEven ? AlertKind.threshold : AlertKind.changePct,
            direction: i.isEven ? AlertDirection.above : null,
            thresholdEgp: i.isEven ? Decimal.parse('${4000 + i * 100}') : null,
            changePct: i.isOdd ? Decimal.parse('3') : null,
            basis: AlertBasis.sell,
            active: i != 1,
            createdAt: kTestNow.subtract(Duration(days: 3 + i)),
          ));
        }
        addTearDown(portfolioDb.close);
        addTearDown(alertsDb.close);
        final h = tester.ensureSemantics();
        await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('app'),
          child: ProviderScope(
            overrides: [
              lockProvider.overrideWith(() => _Unlocked()),
              authProvider.overrideWith(_SignedIn.new),
              spotProviderProvider.overrideWithValue(MockProvider()),
              portfolioDbProvider.overrideWith((ref) async => portfolioDb),
              alertsDbProvider.overrideWith((ref) async => alertsDb),
            ],
            child: const MizanApp(),
          ),
        ));
        await tester.pumpAndSettle();
        final names = en ? ['Home', 'Prices', 'Wallet', 'Alerts', 'More'] : ['الرئيسية', 'الأسعار', 'المحفظة', 'التنبيهات', 'المزيد'];
        final navTop = tester.getTopLeft(find.byType(WaveNav)).dy;
        final viewH = tester.view.physicalSize.height / tester.view.devicePixelRatio;
        for (var k = 0; k < 5; k++) {
          await tester.tap(find.bySemanticsLabel(RegExp(names[k])).last);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '${names[k]} signed-in must not overflow (en=$en x$sc)');
          // القوائم الطويلة تُبنى كسولًا فيكبر أقصى تمرير: نكرر القفز حتى يثبت (نهاية فعلية).
          // القائمة المقصودة: أكبر ListView ارتفاعًا في الشاشة (حتمي)، ونقفز لنهايتها الفعلية.
          final lists = find.byType(ListView).evaluate().toList()
            ..sort((x, y) => (y.size?.height ?? 0).compareTo(x.size?.height ?? 0));
          final mustHaveList = k == 0 || k == 1 || k == 2 || k == 3 || k == 4; // المحفظة والتنبيهات مأهولتان = ListView
          if (mustHaveList) expect(lists, isNotEmpty, reason: '${names[k]} has a ListView (en=$en x$sc)');
          if (lists.isNotEmpty) {
            final lv = lists.first;
            final pos = tester.state<ScrollableState>(find.descendant(of: find.byWidget(lv.widget), matching: find.byType(Scrollable)).first).position;
            var prev = -1.0;
            for (var i = 0; i < 12 && pos.pixels != prev; i++) {
              prev = pos.pixels;
              pos.jumpTo(pos.maxScrollExtent);
              await tester.pumpAndSettle();
            }
            expect(pos.pixels, pos.maxScrollExtent, reason: '${names[k]}: real end of list (en=$en x$sc)');
            if (sc == 2.0 && mustHaveList) expect(pos.maxScrollExtent > 0, isTrue, reason: '${names[k]}: content overflows the viewport at x2, so the end-of-scroll check is meaningful');
            final delegate = (lv.widget as ListView).childrenDelegate;
            if (delegate is SliverChildListDelegate) {
              final lastW = delegate.children.last;
              final lastF = find.byWidget(lastW);
              expect(lastF, findsOneWidget, reason: '${names[k]}: last row built at the end (en=$en x$sc)');
              final r = tester.getRect(lastF);
              expect(r.top >= 0 && r.bottom <= navTop + 0.5, isTrue,
                  reason: '${names[k]}: last row rect $r must be fully above nav top $navTop (en=$en x$sc)');
              // لا يعترض الشريط النقر عند مركز الصف: لا عنصر من مسار الاختبار تابع لـ WaveNav.
              final hit = tester.hitTestOnBinding(r.center);
              final navRo = tester.renderObject(find.byType(WaveNav));
              final inNav = hit.path.any((h) {
                final t = h.target;
                if (t is! RenderObject) return false;
                RenderObject? c = t;
                while (c != null) {
                  if (identical(c, navRo)) return true;
                  c = c.parent;
                }
                return false;
              });
              expect(inNav, isFalse, reason: '${names[k]}: hit at last row centre must not land on the nav (en=$en x$sc)');
            } else if (mustHaveList) {
              // قائمة builder (التنبيهات): آخر MizanCard مرئية داخل القائمة هي آخر صف مبني فعلًا.
              final cards = find.descendant(of: find.byWidget(lv.widget), matching: find.byType(MizanCard));
              expect(cards, findsWidgets, reason: '${names[k]}: builder list must build rows at the end (en=$en x$sc)');
              final lastCard = cards.evaluate().last;
              if (k == 3) {
                // هوية آخر صف مبني: لازم يكون آخر قاعدة مزروعة فعلًا (الأقدم created_at،
                // والترتيب تنازلي = SILVER_925)، مش أي صف حدث أنه اتبنى — منعًا لنجاح كاذب من ذيل جزئي.
                final lastLabel = en ? 'Silver 925' : 'فضة 925';
                expect(
                  find.descendant(of: find.byWidget(lastCard.widget), matching: find.textContaining(lastLabel)),
                  findsOneWidget,
                  reason: 'Alerts: last built row must be the actual last seeded rule ($lastLabel) (en=$en x$sc)',
                );
              }
              final r = tester.getRect(find.byWidget(lastCard.widget));
              expect(r.top >= 0 && r.bottom <= navTop + 0.5, isTrue,
                  reason: '${names[k]}: last built row rect $r must be fully above nav top $navTop (en=$en x$sc)');
              final hit = tester.hitTestOnBinding(r.center);
              final navRo = tester.renderObject(find.byType(WaveNav));
              final inNav = hit.path.any((h) {
                final t = h.target;
                if (t is! RenderObject) return false;
                RenderObject? c = t;
                while (c != null) {
                  if (identical(c, navRo)) return true;
                  c = c.parent;
                }
                return false;
              });
              expect(inNav, isFalse, reason: '${names[k]}: hit at last built row centre must not land on the nav (en=$en x$sc)');
            }
          }
          // كل نص ظاهر كليًا داخل الشاشة بعد التمرير لآخره يقع فوق الشريط (آخر صف لا يغطيه الشريط).
          var worst = 0.0;
          var checked = 0;
          final horizontal = <String>[];
          final clipped = <String>[];
          for (final e in find.descendant(of: find.byType(Scaffold).first, matching: find.byType(Text)).evaluate()) {
            final box = e.renderObject as RenderBox?;
            if (box == null || !box.attached || !box.hasSize) continue;
            final r = box.localToGlobal(Offset.zero) & box.size;
            if (e.findAncestorWidgetOfExactType<WaveNav>() != null) continue; // نص الشريط نفسه (بالنسب لا بالموضع)
            if (r.top < viewH && r.bottom > viewH) clipped.add('${(e.widget as Text).data} bottom=${r.bottom.toStringAsFixed(1)}');
            if (r.top < 0 || r.bottom > viewH) continue; // خارج الشاشة
            checked++;
            if (r.left < -0.5 || r.right > 360.5) horizontal.add('${(e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText()} l=${r.left.toStringAsFixed(1)} r=${r.right.toStringAsFixed(1)}');
            if (r.bottom > worst) worst = r.bottom;
          }
          expect(clipped, isEmpty, reason: '${names[k]}: text straddling the screen bottom after scroll to end (en=$en x$sc)');
          expect(horizontal, isEmpty, reason: '${names[k]}: text beyond the 360dp width (en=$en x$sc)');
          expect(checked > 0, isTrue, reason: '${names[k]}: no visible text measured (vacuous check)');
          expect(worst <= navTop + 0.5, isTrue, reason: '${names[k]}: lowest visible text bottom $worst must be above nav top $navTop (en=$en x$sc, checked $checked)');
        }
        h.dispose();
      });
    }
  }
}
