import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/lock_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// اختبارات قفل التطبيق (19.5): تجزئة غير صريحة، تحقق، تقييد محاولات، مهلة دورة الحياة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late Map<String, String> secureStore;

  void mockSecureStorage() {
    secureStore = <String, String>{};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map<dynamic, dynamic>? ?? {};
      final key = args['key'] as String? ?? '';
      switch (call.method) {
        case 'read':
          return secureStore[key];
        case 'write':
          secureStore[key] = args['value'] as String? ?? '';
          return null;
        case 'delete':
          secureStore.remove(key);
          return null;
        case 'deleteAll':
          secureStore.clear();
          return null;
        case 'readAll':
          return Map<String, String>.from(secureStore);
      }
      return null;
    });
  }

  late ProviderContainer container;
  late LockController c;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    mockSecureStorage();
    container = ProviderContainer();
    addTearDown(container.dispose);
    c = container.read(lockProvider.notifier);
  });

  test('تعيين الرقم يخزن تجزئة لا نصًا صريحًا ويفعّل القفل', () async {
    await c.setPinAndEnable('1234');
    expect(c.state.enabled, isTrue);
    expect(c.state.hasPin, isTrue);
    // لا يُحفظ الرقم نصًا في أي مفتاح.
    expect(secureStore.values.any((v) => v.contains('1234')), isFalse);
    expect(secureStore.keys, containsAll(['lock.salt_b64', 'lock.pin_sha256']));
  });

  test('التحقق: الرقم الصحيح يفتح ويصفّر العدّاد، والغلط يزيده', () async {
    await c.setPinAndEnable('1234');
    c.lockNow();
    expect(c.state.isLocked, isTrue);

    expect(await c.verifyPin('9999'), isFalse);
    expect(c.state.failedAttempts, 1);
    expect(c.state.isLocked, isTrue);

    expect(await c.verifyPin('1234'), isTrue);
    expect(c.state.isLocked, isFalse);
    expect(c.state.failedAttempts, 0);
  });

  test('قاعدة تقييد المحاولات: أقل من 5 بلا حظر، ثم تتصاعد المدة', () {
    expect(lockoutForFailedAttempts(4), Duration.zero);
    expect(lockoutForFailedAttempts(5), const Duration(seconds: 30));
    expect(lockoutForFailedAttempts(9), const Duration(seconds: 30));
    expect(lockoutForFailedAttempts(10), const Duration(seconds: 60));
    expect(lockoutForFailedAttempts(15), const Duration(seconds: 120));
    expect(lockoutForFailedAttempts(500).inMinutes, 30); // سقف
  });

  test('خمس محاولات غلط تحظر مؤقتًا والتحقق مرفوض أثناء الحظر', () async {
    await c.setPinAndEnable('1234');
    for (var i = 0; i < 5; i++) {
      expect(await c.verifyPin('0000'), isFalse);
    }
    expect(c.state.isLockedOut, isTrue);
    // حتى الرقم الصحيح مرفوض أثناء الحظر.
    expect(await c.verifyPin('1234'), isFalse);
  });

  test('مهلة دورة الحياة: فورًا يقفل بأي خلفية، 5 دقائق تتسامح مع الأقصر', () async {
    await c.setPinAndEnable('1234');

    c.onResumedAfterBackground(const Duration(seconds: 3));
    expect(c.state.isLocked, isTrue, reason: 'الافتراضي فورًا');

    await c.setTimeout(LockTimeout.fiveMinutes);
    final c2 = c;
    c2.onResumedAfterBackground(const Duration(seconds: 3));
    // الحالة بقيت مقفلة من الاختبار السابق؛ نفتحها أولًا.
    await c2.verifyPin('1234');
    c2.onResumedAfterBackground(const Duration(minutes: 2));
    expect(c2.state.isLocked, isFalse, reason: 'دقيقتان أقل من المهلة');
    c2.onResumedAfterBackground(const Duration(minutes: 6));
    expect(c2.state.isLocked, isTrue, reason: 'ست دقائق تتجاوز المهلة');
  });

  test('lockNow لا يقفل لما القفل خامل أو بلا رقم سري', () {
    c.lockNow();
    expect(c.state.isLocked, isFalse);
  });

  test('نسيت الرقم السري: إعادة الضبط تحذف بيانات القفل فقط', () async {
    await c.setPinAndEnable('1234');
    await c.resetAfterForgotten();
    expect(c.state.enabled, isFalse);
    expect(c.state.hasPin, isFalse);
    expect(secureStore, isEmpty);
  });

  test('الإيقاف يحذف الرقم وبيانات القفل', () async {
    await c.setPinAndEnable('1234');
    await c.disable();
    expect(c.state.enabled, isFalse);
    expect(secureStore.containsKey('lock.pin_sha256'), isFalse);
  });
}
