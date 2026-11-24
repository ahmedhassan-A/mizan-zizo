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

    expect(await c.verifyPin('9999'), isFalse);
    expect(c.state.failedAttempts, 1);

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

  test('«نسيت الرقم السري» بلا مسح غير مشروط: لا دالة استرجاع تفتح القفل', () async {
    await c.setPinAndEnable('1234');
    c.lockNow();
    // لا توجد resetAfterForgotten: الطريقة الوحيدة للفتح هي الرقم الصحيح أو المصادقة البيومترية.
    expect(secureStore['lock.pin_sha256'], isNotNull);
  });

  test('الاشتقاق بطيء PBKDF2 بالصيغة الكاملة: خطأ لا يفتح وصيغة مغشوشة مرفوضة', () async {
    await c.setPinAndEnable('1234');
    final stored = secureStore['lock.pin_sha256']!;
    expect(stored.startsWith('pbkdf2sha256\$100000\$'), isTrue);
    expect(stored.contains('1234'), isFalse);
    final salt = <int>[1, 2, 3, 4];
    expect(verifyPinHash('1234', salt, hashPin('1234', salt)), isTrue);
    expect(verifyPinHash('4321', salt, hashPin('1234', salt)), isFalse);
    expect(verifyPinHash('1234', salt, 'pbkdf2sha256\$1\$AAAA'), isFalse); // جولات مختلفة
    expect(verifyPinHash('1234', salt, 'garbage'), isFalse);
  });

  test('إعادة تشغيل التطبيق بقفل مفعّل تفتحه مقفولًا (لا تجاوز بإعادة الفتح)', () async {
    await c.setPinAndEnable('1234');
    await c.verifyPin('1234'); // فتح جلسة أولى
    expect(c.state.isLocked, isFalse);

    // محاكاة إعادة تشغيل: حاوية جديدة بنفس التخزين.
    container.dispose();
    container = ProviderContainer();
    final c2 = container.read(lockProvider.notifier);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(lockProvider).isLocked, isTrue);
    expect(container.read(lockProvider).enabled, isTrue);
    // والفتح بالرقم الصحيح ما زال يعمل بعد إعادة التشغيل.
    expect(await c2.verifyPin('1234'), isTrue);
  });

  test('عدّاد المحاولات والحظر المؤقت يبقيان بعد إعادة التشغيل', () async {
    await c.setPinAndEnable('1234');
    for (var i = 0; i < 5; i++) {
      await c.verifyPin('0000');
    }
    expect(c.state.isLockedOut, isTrue);

    container.dispose();
    container = ProviderContainer();
    final c2 = container.read(lockProvider.notifier);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(container.read(lockProvider).failedAttempts, 5);
    expect(container.read(lockProvider).isLockedOut, isTrue);
    // الرقم الصحيح مرفوض أثناء الحظر حتى بعد إعادة التشغيل.
    expect(await c2.verifyPin('1234'), isFalse);
  });

  test('الإيقاف يحذف الرقم وبيانات القفل', () async {
    await c.setPinAndEnable('1234');
    await c.disable();
    expect(c.state.enabled, isFalse);
    expect(secureStore.containsKey('lock.pin_sha256'), isFalse);
  });

  test('القفل مفعّل وتعذّرت قراءة التخزين الآمن: يبقى مقفولًا ولا يُفتح عند العطل', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'lock.enabled': true});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'keystore'));
    final cc = ProviderContainer();
    addTearDown(cc.dispose);
    cc.read(lockProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(cc.read(lockProvider).isLocked, isTrue);
    expect(cc.read(lockProvider).hasPin, isTrue);
    expect(await cc.read(lockProvider.notifier).verifyPin('1234'), isFalse);
    expect(cc.read(lockProvider).isLocked, isTrue);
    expect(cc.read(lockProvider).failedAttempts, 0, reason: 'عطل التخزين لا يُحتسب محاولة خاطئة');
  });

  test('القفل غير مفعّل وفشل التخزين: التطبيق يفتح كما كان', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => throw PlatformException(code: 'keystore'));
    final cc = ProviderContainer();
    addTearDown(cc.dispose);
    cc.read(lockProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(cc.read(lockProvider).isLocked, isFalse);
  });

  test('قفل مفعّل بلا رقم محفوظ (Keystore اتمسح/استرجاع): يبقى مقفولًا ولا يفتح، والبيانات لا تُمسح', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'lock.enabled': true});
    secureStore.clear();
    final cc = ProviderContainer();
    addTearDown(cc.dispose);
    final lc = cc.read(lockProvider.notifier);
    cc.read(lockProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final st = cc.read(lockProvider);
    expect(st.enabled, isTrue);
    expect(st.isLocked, isTrue);
    expect(st.credentialMissing, isTrue);
    expect(await lc.verifyPin('1234'), isFalse);
    expect(cc.read(lockProvider).isLocked, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('lock.enabled'), isTrue, reason: 'لا مسح صامت لإعداد القفل');
  });

  test('تقديم ساعة الجهاز لا يختصر الحظر داخل العملية (ساعة رتيبة)', () async {
    await c.setPinAndEnable('1234');
    for (var i = 0; i < 5; i++) {
      await c.verifyPin('0000');
    }
    expect(c.state.isLockedOut, isTrue);
    // محاكاة تقديم ساعة الجهاز: نمسح الحظر الجداري من الحالة كما لو انتهى
    c.state = c.state.copyWith(clearLockedOutUntil: true);
    expect(c.state.isLockedOut, isFalse);
    expect(await c.verifyPin('1234'), isFalse, reason: 'الرقم الصحيح مرفوض ما دام حظر الساعة الرتيبة قائمًا');
    expect(c.state.isLockedOut, isTrue, reason: 'الحظر يُعاد من الساعة الرتيبة');
  });

  test('عودة من الخلفية بمدة سالبة (الساعة رجعت للوراء) تقفل حتى مع مهلة 5 دقائق', () async {
    await c.setPinAndEnable('1234');
    await c.setTimeout(LockTimeout.fiveMinutes);
    c.onResumedAfterBackground(const Duration(seconds: 10));
    expect(c.state.isLocked, isFalse);
    c.onResumedAfterBackground(const Duration(minutes: -30));
    expect(c.state.isLocked, isTrue);
  });
}
