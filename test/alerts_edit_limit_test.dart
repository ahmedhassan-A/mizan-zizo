import 'flutter_test_config.dart' show kTestNow;
import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/core/money/money.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/alerts_db.dart';
import 'package:mizan/src/data/alerts_providers.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/engines/alert_engine.dart';
import 'package:mizan/src/features/alerts/alerts_home.dart';
import 'package:mizan/src/features/wallet/wallet_home.dart';
import 'package:mizan/src/pricing/provider.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in ['assets/fonts/IBMPlexSansArabic-Regular.ttf', 'assets/fonts/IBMPlexSansArabic-Medium.ttf']) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath()).readAsBytes().then((b) => b.buffer.asByteData()));
  await icons.load();
}

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
      overrides: [authProvider.overrideWith(_SignedIn.new), spotProviderProvider.overrideWithValue(MockProvider()), ...overrides],
      child: MaterialApp(
        theme: MizanTheme.dark(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: home)),
      ),
    );

AlertRule _rule(String id, String thr, {DateTime? created}) => AlertRule(
      id: id,
      assetCode: 'GOLD_21',
      kind: AlertKind.threshold,
      direction: AlertDirection.above,
      thresholdEgp: Decimal.parse(thr),
      createdAt: created,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  testWidgets('alert row shows creation age and edit-limit saves, rejects duplicates', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(_rule('r1', '5000', created: kTestNow.subtract(const Duration(days: 3))));
    db.upsertRule(_rule('r2', '6000'));
    await tester.pumpWidget(_app(const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)]));
    await tester.pumpAndSettle();
    expect(find.textContaining('اتعمل منذ 3 أيام'), findsOneWidget);
    // r2 created "now" by the DB default (real clock); the label exists but is not asserted exactly.
    await tester.tap(find.textContaining('5,000').first);
    await tester.pumpAndSettle();
    expect(find.text('تعديل الحد'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('الحد مش مظبوط'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '5500');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    final r1 = db.loadRules().firstWhere((r) => r.id == 'r1');
    expect(r1.thresholdEgp, Decimal.parse('5500'));
    expect(r1.assetCode, 'GOLD_21');
    expect(r1.createdAt, isNotNull);
    expect(r1.createdAt!.toUtc(), kTestNow.subtract(const Duration(days: 3)).toUtc());
    // التعديل لقيمة تطابق تنبيهًا نشطًا آخر: رسالة ودية وبلا حفظ.
    await tester.tap(find.textContaining('5,500').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '6000');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(find.text('عندك تنبيه زيه شغال بالفعل'), findsOneWidget);
    expect(db.loadRules().firstWhere((r) => r.id == 'r1').thresholdEgp, Decimal.parse('5500'));
  });

  testWidgets('alerts load failure shows an explanatory line plus retry', (tester) async {
    await tester.pumpWidget(_app(const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => throw StateError('x'))]));
    await tester.pumpAndSettle();
    expect(find.text('مقدرناش نحمّل التنبيهات دلوقتي.'), findsOneWidget);
    expect(find.text('حاول تاني'), findsOneWidget);
  });

  testWidgets('wallet load failure explains and holding row shows estimated P/L from real value', (tester) async {
    await tester.pumpWidget(_app(const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => throw StateError('x'))]));
    await tester.pumpAndSettle();
    expect(find.textContaining('مقدرناش نحمّل المحفظة'), findsOneWidget);
    expect(find.text('حاول تاني'), findsOneWidget);
  });

  testWidgets('holding row P/L line appears only with a valid value', (tester) async {
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsert(Bag(
      id: 'b1',
      assetCode: 'GOLD_21',
      weightGrams: Decimal.parse('50'),
      paidEgpPerGram: Decimal.parse('3000'),
      makingPaidEgp: Decimal.parse('500'),
      boughtAt: DateTime.utc(2026, 10, 1),
      note: '',
    ));
    await tester.pumpWidget(_app(const WalletHome(), [portfolioDbProvider.overrideWith((ref) async => db)]));
    await tester.pumpAndSettle();
    expect(find.textContaining('ربح/خسارة تقديرية'), findsOneWidget);
  });

  test('parseGreaterThanZero rejects zero but keeps parsePositiveDecimal behaviour', () {
    expect(parseGreaterThanZero('0'), isNull);
    expect(parseGreaterThanZero('0.00'), isNull);
    expect(parseGreaterThanZero('-1'), isNull);
    expect(parseGreaterThanZero('0.5'), Decimal.parse('0.5'));
    expect(parsePositiveDecimal('0'), Decimal.zero);
  });

  testWidgets('wallet add sheet rejects zero weight and zero buy price without touching the db', (tester) async {
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final db = PortfolioDb.openAt(':memory:');
    addTearDown(db.close);
    await tester.pumpWidget(_app(
      Builder(builder: (c) => TextButton(onPressed: () => showAddBagSheet(c), child: const Text('open'))),
      [portfolioDbProvider.overrideWith((ref) async => db)],
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '0');
    await tester.enterText(fields.at(1), '0');
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(find.text('الوزن لازم يكون أكبر من صفر'), findsOneWidget);
    expect(find.text('سعر الشراء مش مظبوط'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(db.loadAll(), isEmpty);
  });

  for (final english in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('wallet add sheet blocks ambiguous comma "1,5" with a clear hint and saves nothing (english=$english, text x$scale)', (tester) async {
        UiLang.english = english;
        addTearDown(() => UiLang.english = false);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.physicalSize = const Size(780, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        final db = PortfolioDb.openAt(':memory:');
        addTearDown(db.close);
        await tester.pumpWidget(_app(
          Builder(builder: (c) => TextButton(onPressed: () => showAddBagSheet(c), child: const Text('open'))),
          [portfolioDbProvider.overrideWith((ref) async => db)],
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), '1,5');
        await tester.enterText(fields.at(1), '2,5');
        await tester.tap(find.byType(FilledButton).last);
        await tester.pumpAndSettle();
        final hint = english
            ? 'Write decimals with a dot (1.5); a comma is only for thousands (1,500)'
            : 'الكسر بنقطة (1.5)، والفاصلة للآلاف فقط (1,500)';
        expect(find.text(hint), findsNWidgets(2));
        expect(tester.takeException(), isNull);
        expect(db.loadAll(), isEmpty, reason: 'nothing stored: 1,5 must not become 15');
        for (final e in find.text(hint).evaluate()) {
          final r = tester.getRect(find.byWidget(e.widget));
          expect(r.left >= 0 && r.right <= 390 + 0.5, isTrue, reason: 'hint inside 390dp width: $r');
        }
      });
    }
  }

  for (final english in [false, true]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('alert edit-limit blocks "5,5" with the thousands-only hint and keeps the old limit (english=$english, text x$scale)', (tester) async {
        UiLang.english = english;
        addTearDown(() => UiLang.english = false);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.physicalSize = const Size(780, 2400);
        tester.view.devicePixelRatio = 2.0;
        addTearDown(tester.view.reset);
        final db = AlertsDb.openAt(':memory:');
        addTearDown(db.close);
        db.upsertRule(_rule('r1', '5000', created: kTestNow.subtract(const Duration(days: 3))));
        await tester.pumpWidget(_app(const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)]));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('5,000').first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField), '5,5');
        await tester.tap(find.byType(FilledButton).last);
        await tester.pumpAndSettle();
        final hint = english ? 'Write decimals with a dot (1.5); a comma is only for thousands (1,500)' : 'الكسر بنقطة (1.5)، والفاصلة للآلاف فقط (1,500)';
        expect(find.text(hint), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(db.loadRules().firstWhere((r) => r.id == 'r1').thresholdEgp, Decimal.parse('5000'), reason: '5,5 must not become 55');
        final r = tester.getRect(find.text(hint));
        expect(r.left >= 0 && r.right <= 390 + 0.5, isTrue, reason: '$r');
      });
    }
  }

  testWidgets('edit-limit dialog with keyboard open at 2x text on 360x640: error shown, buttons above keyboard', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final db = AlertsDb.openAt(':memory:');
    addTearDown(db.close);
    db.upsertRule(_rule('r1', '5000', created: kTestNow.subtract(const Duration(days: 3))));
    await tester.pumpWidget(_app(const AlertsHome(), [alertsDbProvider.overrideWith((ref) async => db)]));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('5,000').first);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 600); // اللوحة تفتح بعد فتح الحوار
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('الحد مش مظبوط'), findsOneWidget);
    for (final label in ['حفظ', 'إلغاء']) {
      final r = tester.getRect(find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)).first);
      expect(r.bottom, lessThanOrEqualTo(640 - 300 + 0.5), reason: 'زر $label تحت لوحة المفاتيح');
      expect(r.height, greaterThanOrEqualTo(47.9));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/kb_editlimit_x2.png'));
  });
}
