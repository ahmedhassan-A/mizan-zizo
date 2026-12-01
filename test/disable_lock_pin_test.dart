import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide LockState;
import 'package:mizan/src/core/ui_lang.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:mizan/src/features/more/more_screen.dart';
import 'package:mizan/src/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late Map<String, String> store;

  setUp(() {
    UiLang.english = true;
    addTearDown(() => UiLang.english = false);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final a = call.arguments as Map<dynamic, dynamic>? ?? {};
          final k = a['key'] as String? ?? '';
          switch (call.method) {
            case 'read':
              return store[k];
            case 'write':
              store[k] = a['value'] as String? ?? '';
              return null;
            case 'delete':
              store.remove(k);
              return null;
            case 'readAll':
              return Map<String, String>.from(store);
          }
          return null;
        });
  });

  Future<ProviderContainer> pump(WidgetTester t) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2.0;
    addTearDown(t.view.reset);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    await c.read(lockProvider.notifier).setPinAndEnable('1234');
    await t.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: MizanTheme.dark(),
          home: const Scaffold(body: _Host()),
        ),
      ),
    );
    await t.pump();
    return c;
  }

  testWidgets('dialog: wrong PIN keeps the lock, right PIN pops true', (
    t,
  ) async {
    final c = await pump(t);
    bool? result;
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('disable-lock-pin')), '9999');
    await t.tap(find.byKey(const Key('disable-lock-confirm')));
    await t.pumpAndSettle();
    expect(find.text('Wrong PIN'), findsOneWidget);
    expect(c.read(lockProvider).enabled, isTrue);
    expect(
      c.read(lockProvider).failedAttempts,
      1,
      reason: 'shares the lockout counter with the lock screen',
    );
    await t.enterText(find.byKey(const Key('disable-lock-pin')), '1234');
    await t.tap(find.byKey(const Key('disable-lock-confirm')));
    await t.pumpAndSettle();
    expect(find.byType(DisableLockDialog), findsNothing);
    expect(_Host.last, true);
    result = _Host.last;
    expect(result, isTrue);
  });

  testWidgets('dialog: cancel returns false and changes nothing', (t) async {
    final c = await pump(t);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(_Host.last, false);
    expect(c.read(lockProvider).enabled, isTrue);
  });

  testWidgets(
    'More screen: switching the lock off asks for the PIN; cancel keeps it, right PIN turns it off',
    (t) async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      t.view.physicalSize = const Size(780, 3000);
      t.view.devicePixelRatio = 2.0;
      addTearDown(t.view.reset);
      await c.read(lockProvider.notifier).setPinAndEnable('1234');
      await t.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: MaterialApp(
            theme: MizanTheme.dark(),
            home: const Scaffold(body: MoreScreen(settingsOnly: true)),
          ),
        ),
      );
      await t.pump();
      for (
        var i = 0;
        i < 12 && find.byType(SwitchListTile).evaluate().isEmpty;
        i++
      ) {
        await t.drag(find.byType(ListView).first, const Offset(0, -500));
        await t.pump();
      }
      final sw = find.byType(SwitchListTile).first;
      await t.ensureVisible(sw);
      await t.pumpAndSettle();
      await t.tap(sw);
      await t.pumpAndSettle();
      expect(find.byType(DisableLockDialog), findsOneWidget);
      expect(
        c.read(lockProvider).enabled,
        isTrue,
        reason: 'still on while the dialog is open',
      );
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(c.read(lockProvider).enabled, isTrue);
      await t.tap(sw);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('disable-lock-pin')), '1234');
      await t.tap(find.byKey(const Key('disable-lock-confirm')));
      await t.pumpAndSettle();
      expect(c.read(lockProvider).enabled, isFalse);
    },
  );
}

class _Host extends StatelessWidget {
  const _Host();
  static bool? last;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () async => last = await showDialog<bool>(
      context: context,
      builder: (_) => const DisableLockDialog(),
    ),
    child: const Text('open'),
  );
}
