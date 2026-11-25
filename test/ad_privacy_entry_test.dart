// ignore_for_file: depend_on_referenced_packages

import 'package:material_ui/material_ui.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/l10n/strings_ext.dart';
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/ad_consent.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'support/flutter_paths.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _P implements AdConsentPlatform {
  bool required = true;
  int shown = 0;
  @override
  Future<AdConsentState> refresh() async => AdConsentState(canRequestAds: true, privacyOptionsRequired: required);
  @override
  Future<AdConsentState> reread() async => AdConsentState(canRequestAds: true, privacyOptionsRequired: required);
  @override
  Future<void> showPrivacyOptions() async {
    shown++;
    required = false; // النموذج غيّر الحالة (مثلًا الموافقة اكتملت)
  }

  @override
  Future<bool> canRequestNow() async => true;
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
  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _fonts();
  });
  tearDown(() => UiLang.english = false);

  Future<ProviderContainer> pump(WidgetTester t, AdConsentPlatform? p, {bool en = false}) async {
    UiLang.english = en;
    t.view.physicalSize = const Size(800, 6000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final c = ProviderContainer(overrides: [adConsentPlatformProvider.overrideWithValue(p)]);
    addTearDown(c.dispose);
    await c.read(adConsentProvider.notifier).start();
    await t.pumpWidget(UncontrolledProviderScope(
      container: c,
      child: MaterialApp(
        theme: MizanTheme.dark(),
        locale: Locale(en ? 'en' : 'ar'),
        supportedLocales: AppStrings.supportedLocales,
        localizationsDelegates: [AppStrings.delegate, ...GlobalMaterialLocalizations.delegates],
        home: Directionality(
          textDirection: en ? TextDirection.ltr : TextDirection.rtl,
          child: const Scaffold(body: MoreScreen()),
        ),
      ),
    ));
    await t.pumpAndSettle();
    return c;
  }

  testWidgets('بلا منصة (لا إعلانات في البناء): لا زر خيارات الخصوصية', (t) async {
    await pump(t, null);
    expect(find.byKey(const Key('ad-privacy-entry'), skipOffstage: false), findsNothing);
  });

  testWidgets('مطلوب: الزر ظاهر، وبعد عرض النموذج والتحديث يختفي', (t) async {
    final p = _P();
    await pump(t, p);
    final entry = find.byKey(const Key('ad-privacy-entry'), skipOffstage: false);
    expect(entry, findsOneWidget);
    await t.ensureVisible(entry);
    await t.tap(entry);
    await t.pumpAndSettle();
    expect(p.shown, 1);
    expect(find.byKey(const Key('ad-privacy-entry'), skipOffstage: false), findsNothing);
  });

  testWidgets('غير مطلوب: الزر مخفي', (t) async {
    await pump(t, _P()..required = false);
    expect(find.byKey(const Key('ad-privacy-entry'), skipOffstage: false), findsNothing);
  });

  for (final lang in ['ar', 'en']) {
    testWidgets('مظهر زر خيارات الخصوصية ($lang) داخل قسم القانوني', (t) async {
      await pump(t, _P(), en: lang == 'en');
      final entry = find.byKey(const Key('ad-privacy-entry'), skipOffstage: false);
      await t.ensureVisible(entry);
      await t.pumpAndSettle();
      await expectLater(find.byType(MoreScreen), matchesGoldenFile('goldens/ad_privacy_entry_$lang.png'));
    });
  }
}
