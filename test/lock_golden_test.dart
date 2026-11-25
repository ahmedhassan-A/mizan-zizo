import 'support/flutter_paths.dart';
import 'dart:io';

import 'package:flutter/services.dart' as services;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/data/settings.dart';
import 'package:mizan/src/features/auth/lock_screen.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حالة قفل جاهزة للجولدن: مفعّل ومقفول بلا تخزين آمن فعلي.
class _Locked extends LockController {
  _Locked({this.locked = true, this.enabled = true});

  final bool locked;
  final bool enabled;

  @override
  LockState build() => LockState(enabled: enabled, hasPin: enabled, isLocked: locked);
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues(<String, Object>{});
  setUp(() async {
    await _fonts();
    // منع تنفيذ التخزين الآمن داخل LockController._load للمزيد-جولدن (الحالة مُتجاوزة).
    const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'readAll') return <String, String>{};
      return null;
    });
  });

  testWidgets('lock screen', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [lockProvider.overrideWith(_Locked.new)],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: const LockScreen(),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(LockScreen), matchesGoldenFile('goldens/lock_screen.png'));
  });

  testWidgets('more screen with lock section', (tester) async {
    tester.view.physicalSize = const Size(780, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Locked(locked: false)),
        settingsProvider.overrideWith(SettingsController.new),
      ],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: MoreScreen())),
      ),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MoreScreen), matchesGoldenFile('goldens/more_lock.png'));
  });

  testWidgets('more screen lock timeout scrolled x1', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Locked(locked: false)),
        settingsProvider.overrideWith(SettingsController.new),
      ],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: MoreScreen())),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('mizan-segmented')), 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final labels = find.descendant(of: find.byKey(const Key('mizan-segmented')), matching: find.byType(InkWell));
    await tester.tap(labels.at(1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/more_lock_timeout_x1.png'));
  });

  testWidgets('more screen lock timeout scrolled x2', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        lockProvider.overrideWith(() => _Locked(locked: false)),
        settingsProvider.overrideWith(SettingsController.new),
      ],
      child: MaterialApp(
      debugShowCheckedModeBanner: false,
        theme: MizanTheme.dark(),
        locale: const Locale('ar'),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        supportedLocales: const [Locale('ar')],
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: MoreScreen())),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const Key('mizan-segmented')), 300, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
    final labels = find.descendant(of: find.byKey(const Key('mizan-segmented')), matching: find.byType(InkWell));
    await tester.tap(labels.at(1));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('goldens/more_lock_timeout_x2.png'));
  });
}
