import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mizan/src/data/auth_state.dart';
import 'package:mizan/src/data/portfolio_db.dart';
import 'package:mizan/src/data/portfolio_providers.dart';
import 'package:mizan/src/core/format/numfmt.dart';
import 'package:mizan/src/data/zakat_record.dart';
import 'package:mizan/src/engines/zakat_engine.dart';
import 'package:mizan/src/features/zakat/zakat_history.dart';
import 'package:mizan/src/features/zakat/zakat_pdf.dart';
import 'package:mizan/src/pricing/models.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthController {
  @override
  AuthState build() => const AuthState(status: AuthStatus.signedIn, email: 'dev@mizan.app', userId: 'dev-user');
}

Future<void> _fonts() async {
  final loader = services.FontLoader('IBMPlexSansArabic');
  for (final f in [
    'assets/fonts/IBMPlexSansArabic-Regular.ttf',
    'assets/fonts/IBMPlexSansArabic-Medium.ttf',
    'assets/fonts/IBMPlexSansArabic-SemiBold.ttf',
  ]) {
    loader.addFont(File(f).readAsBytes().then((b) => b.buffer.asByteData()));
  }
  await loader.load();
  final icons = services.FontLoader('MaterialIcons')
    ..addFont(File(materialIconsPath())
        .readAsBytes()
        .then((b) => b.buffer.asByteData()));
  await icons.load();
}

Widget _frame(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: MizanTheme.dark(),
      locale: const Locale('ar'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('ar')],
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: child)),
    );


Decimal d(String s) => Decimal.parse(s);

ZakatRecord _rec(String id, String gold, DateTime at) {
  final inputs = ZakatInputs(goldGramsByKarat: {21: d(gold), 18: d('10.5')}, silverGramsByPurity: const {}, cashEgp: d('50000'));
  final result = ZakatEngine().compute(inputs,
      gold24GramPriceEgp: d('4000'),
      goldGramPriceByKarat: {24: d('4000'), 21: d('3500'), 18: d('3000'), 14: d('2300')},
      silverGramPriceByPurity: {999: d('50'), 925: d('46'), 800: d('40')});
  final data = buildZakatReportData(
      inputs: inputs,
      result: result,
      format: MizanFormat(MizanNumerals.latn),
      stamp: SourceStamp.demo,
      capturedAt: DateTime(2026, 11, 22, 12, 30),
      date: at);
  return ZakatRecord(
      id: id,
      savedAt: at.toUtc(),
      dueText: MizanFormat(MizanNumerals.latn).egpExact(result.dueEgp),
      reached: result.reached,
      reportJson: data.encode());
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async => _fonts());

  PortfolioDb seeded() {
    final db = PortfolioDb.openAt(':memory:');
    db.insertZakatRecord(_rec('r1', '100', DateTime.utc(2026, 11, 22, 12)));
    db.insertZakatRecord(_rec('r2', '20', DateTime.utc(2026, 10, 3, 12)));
    return db;
  }

  Future<void> pumpSheet(WidgetTester tester, PortfolioDb db) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        authProvider.overrideWith(_SignedIn.new),
        portfolioDbProvider.overrideWith((ref) async => db),
      ],
      child: _frame(const Align(alignment: Alignment.bottomCenter, child: ZakatHistorySheet())),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('zakat_history', (tester) async {
    await pumpSheet(tester, seeded());
    expect(find.text('سجل الزكاة'), findsOneWidget);
    expect(find.textContaining('الزكاة المستحقة'), findsNWidgets(1)); // r2 دون النصاب أو لا: يُفحص أدناه
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/zakat_history.png'));
  });

  testWidgets('zakat_saved_record', (tester) async {
    final db = seeded();
    await pumpSheet(tester, db);
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('احفظ أو شارك PDF'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/zakat_saved_record.png'));
  });

  testWidgets('فشل حذف سجل الزكاة: رسالة، السجل باقٍ، لا استثناء', (tester) async {
    final db = seeded();
    db.connection.execute("CREATE TRIGGER fail_zr_del BEFORE DELETE ON zakat_records BEGIN SELECT RAISE(ABORT, 'disk'); END");
    await pumpSheet(tester, db);
    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('احذف'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مقدرناش نمسح السجل'), findsOneWidget);
    expect(db.loadZakatRecords(), hasLength(2));
    expect(tester.takeException(), isNull);
    db.close();
  });
}
