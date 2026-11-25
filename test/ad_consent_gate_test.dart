// ignore_for_file: depend_on_referenced_packages

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/core/clock.dart';
import 'package:mizan/src/data/ad_consent.dart';
import 'package:mizan/src/data/pricing_service.dart';
import 'package:mizan/src/data/rewarded_ad.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Gate implements AdConsentGate {
  _Gate({this.ensure, this.now = true, this.throws = false});
  Future<bool> Function()? ensure;
  bool now;
  final bool throws;
  int ensureCalls = 0, nowCalls = 0;
  @override
  Future<bool> canRequestAds() async {
    ensureCalls++;
    if (throws) throw StateError('x');
    return ensure == null ? true : ensure!();
  }

  @override
  Future<bool> canRequestNow() async {
    nowCalls++;
    return now;
  }
}

class _Ad implements PreparedRewardedAd {
  @override
  Future<RewardedAdOutcome> show({required void Function() onEarned}) async {
    onEarned();
    return RewardedAdOutcome.earned;
  }

  @override
  void dispose() {}
}

class _Inner implements RewardedAdGateway {
  int prepares = 0;
  @override
  Future<PreparedRewardedAd?> prepare() async {
    prepares++;
    return _Ad();
  }
}

/// UMP مزيّف يسجّل الترتيب ويتحكم بكل خطوة.
class _FakeUmp implements UmpApi {
  final log = <String>[];
  bool updateOk = true, can = false, required = false, statusThrows = false;
  String? formError;
  @override
  void requestConsentInfoUpdate(void Function() onSuccess, void Function(String) onFailure) {
    log.add('update');
    updateOk ? onSuccess() : onFailure('net');
  }

  @override
  void loadAndShowConsentFormIfRequired(void Function(String?) done) {
    log.add('form');
    done(formError);
  }

  @override
  Future<bool> canRequestAds() async {
    log.add('can');
    return can;
  }

  @override
  Future<bool> privacyOptionsRequired() async {
    log.add('status');
    if (statusThrows) throw StateError('s');
    return required;
  }

  @override
  void showPrivacyOptionsForm(void Function(String?) done) {
    log.add('options');
    done(null);
    required = false;
  }
}

void main() {
  group('غلاف البوابة', () {
    test('بلا موافقة: لا تحميل', () async {
      final inner = _Inner();
      final g = ConsentGatedRewardedGateway(inner: inner, gate: _Gate(ensure: () async => false, now: false), configured: () => true);
      expect(await g.ensureConsent(), AdPermission.consentMissing);
      expect(await g.prepare(), isNull);
    });

    test('prepare: فحص طازج سريع، ولا يستدعي مرحلة النموذج', () async {
      final inner = _Inner();
      final gate = _Gate(now: false);
      final g = ConsentGatedRewardedGateway(inner: inner, gate: gate, configured: () => true);
      expect(await g.prepare(), isNull);
      expect(inner.prepares, 0);
      expect(gate.ensureCalls, 0, reason: 'لا انتظار بشري داخل مرحلة التحميل');
      gate.now = true;
      expect(await g.prepare(), isNotNull);
      expect(gate.nowCalls, 2, reason: 'لا تخزين للمنطقي');
    });

    test('خطأ البوابة: فشل مغلق', () async {
      final inner = _Inner();
      final g = ConsentGatedRewardedGateway(inner: inner, gate: _Gate(throws: true), configured: () => true);
      expect(await g.ensureConsent(), AdPermission.technicalFailure, reason: 'عطل تقني ليس «لا موافقة»');
      expect(inner.prepares, 0);
    });

    test('بلا معرّف وحدة: لا يُسأل عن الموافقة', () async {
      final inner = _Inner();
      final gate = _Gate();
      final g = ConsentGatedRewardedGateway(inner: inner, gate: gate, configured: () => false);
      expect(await g.ensureConsent(), AdPermission.notConfigured);
      expect(await g.prepare(), isNull);
      expect(gate.ensureCalls + gate.nowCalls, 0);
    });
  });

  group('محوّل UMP (مزيّف)', () {
    test('الترتيب الرسمي: تحديث ثم نموذج ثم can ثم حالة الخيارات', () async {
      final api = _FakeUmp()
        ..can = true
        ..required = true;
      final s = await UmpAdConsentPlatform(api).refresh();
      expect(api.log, ['update', 'form', 'can', 'status']);
      expect(s.canRequestAds, isTrue);
      expect(s.privacyOptionsRequired, isTrue);
    });

    test('فشل التحديث: لا نموذج، ويُسأل can (موافقة جلسة سابقة)', () async {
      final api = _FakeUmp()
        ..updateOk = false
        ..can = true;
      final s = await UmpAdConsentPlatform(api).refresh();
      expect(api.log, ['update', 'can', 'status']);
      expect(s.canRequestAds, isTrue);
    });

    test('خطأ النموذج لا يمنع السؤال؛ فشل الحالة = لا زر', () async {
      final api = _FakeUmp()
        ..formError = 'x'
        ..statusThrows = true
        ..can = false;
      final s = await UmpAdConsentPlatform(api).refresh();
      expect(s.canRequestAds, isFalse);
      expect(s.privacyOptionsRequired, isFalse);
    });

    test('نموذج الخيارات يُعرض ويكتمل', () async {
      final api = _FakeUmp();
      await UmpAdConsentPlatform(api).showPrivacyOptions();
      expect(api.log, ['options']);
    });
  });

  group('المتحكم', () {
    ProviderContainer boot(AdConsentPlatform? p) {
      final c = ProviderContainer(overrides: [adConsentPlatformProvider.overrideWithValue(p)]);
      addTearDown(c.dispose);
      return c;
    }

    test('بلا منصة: لا شيء ولا إذن', () async {
      final c = boot(null);
      await c.read(adConsentProvider.notifier).start();
      expect(await c.read(adConsentProvider.notifier).canRequestAds(), isFalse);
      expect(c.read(adConsentProvider).privacyOptionsRequired, isFalse);
    });

    test('تحديث الإقلاع مرة واحدة، وcanRequestAds يُقرأ طازجًا كل مرة', () async {
      final api = _FakeUmp()..can = true;
      final c = boot(UmpAdConsentPlatform(api));
      final n = c.read(adConsentProvider.notifier);
      expect(await n.canRequestAds(), isTrue);
      expect(await n.canRequestAds(), isTrue);
      expect(api.log.where((e) => e == 'update').length, 1);
      api.can = false; // المستخدم سحب الموافقة بين طلبين
      expect(await n.canRequestAds(), isFalse);
      expect(c.read(adConsentProvider).canRequestAds, isFalse);
      expect(api.log.where((e) => e == 'update').length, 1);
    });

    test('فشل تحديث الإقلاع يُعاد في الطلب التالي', () async {
      final api = _FakeUmp()..can = true;
      var fail = true;
      final p = _Flaky(UmpAdConsentPlatform(api), () => fail);
      final c = boot(p);
      final n = c.read(adConsentProvider.notifier);
      await n.start();
      expect(c.read(adConsentProvider).canRequestAds, isFalse);
      fail = false;
      expect(await n.canRequestAds(), isTrue);
      expect(p.refreshes, 2);
    });

    test('زر الخيارات: يُعرض ثم يختفي بعد التحديث', () async {
      final api = _FakeUmp()..required = true;
      final c = boot(UmpAdConsentPlatform(api));
      final n = c.read(adConsentProvider.notifier);
      await n.start();
      expect(c.read(adConsentProvider).privacyOptionsRequired, isTrue);
      await n.showPrivacyOptions();
      expect(api.log.sublist(api.log.indexOf('options')), ['options', 'can', 'status']);
      expect(c.read(adConsentProvider).privacyOptionsRequired, isFalse);
    });

    test('بعد الخيارات: إعادة قراءة الإذن والحالة فقط، بلا تحديث ولا نموذج جديد', () async {
      final api = _FakeUmp()..required = true;
      final c = boot(UmpAdConsentPlatform(api));
      final n = c.read(adConsentProvider.notifier);
      await n.start();
      api.log.clear();
      await n.showPrivacyOptions();
      expect(api.log, ['options', 'can', 'status']);
    });

    test('فشل قراءة حالة الزر العابر لا يخفي زرًا لازمًا', () async {
      final api = _FakeUmp()..required = true;
      final c = boot(UmpAdConsentPlatform(api));
      final n = c.read(adConsentProvider.notifier);
      await n.start();
      expect(c.read(adConsentProvider).privacyOptionsRequired, isTrue);
      api.statusThrows = true;
      await n.refresh();
      expect(c.read(adConsentProvider).privacyOptionsRequired, isTrue, reason: 'تحتفظ بالسابق');
    });

    test('فشل التحديث الكامل (استثناء) لا يخفي الزر أيضًا', () async {
      final api = _FakeUmp()..required = true;
      var fail = false;
      final c = boot(_Flaky(UmpAdConsentPlatform(api), () => fail));
      final n = c.read(adConsentProvider.notifier);
      await n.start();
      fail = true;
      await n.refresh();
      expect(c.read(adConsentProvider).privacyOptionsRequired, isTrue);
      expect(c.read(adConsentProvider).canRequestAds, isFalse);
    });

    test('العمليات متسلسلة: لا تداخل بين تحديثين ولا بين نموذج وخيارات', () async {
      final p = _Slow();
      final c = boot(p);
      final n = c.read(adConsentProvider.notifier);
      final a = n.start();
      final b = n.refresh();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(p.maxConcurrent, 1);
      p.release();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      p.release();
      await Future.wait([a, b]);
      expect(p.maxConcurrent, 1);
      expect(p.calls, 2);
    });

    test('بعد السقف: لا عملية جديدة فوق عملية native ما زالت حيّة (الواجهة تتحرر، السلامة تبقى)', () async {
      final p = _Hang();
      final c = ProviderContainer(overrides: [
        adConsentPlatformProvider.overrideWithValue(p),
        adConsentOpCapProvider.overrideWithValue(const Duration(milliseconds: 80)),
      ]);
      addTearDown(c.dispose);
      final n = c.read(adConsentProvider.notifier);
      await n.start(); // الأولى لا ترد: الواجهة تتحرر بالسقف
      expect(c.read(adConsentProvider).canRequestAds, isFalse);
      expect(p.refreshCalls, 1);
      p.hang = false;
      await n.start(); // العملية القديمة حيّة: لا نداء جديد، فشل مغلق
      await n.refresh();
      expect(p.refreshCalls, 1, reason: 'لا تداخل مع عملية native حيّة');
      expect(p.maxActive, 1);
      expect(c.read(adConsentProvider).canRequestAds, isFalse);
      p.lateHang.complete(const AdConsentState(canRequestAds: true)); // ردّ متأخر
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(adConsentProvider).canRequestAds, isFalse, reason: 'الردّ المتأخر لا يكتب فوق الحالة');
      await n.start(); // بعد انتهاء القديمة: عملية جديدة تعمل
      expect(p.refreshCalls, 2);
      expect(c.read(adConsentProvider).canRequestAds, isTrue);
      expect(p.maxActive, 1);
    });

    test('عملية ثانية في الطابور خلف عملية عالقة: لا تبدأ قبل رجوع native، ولا تُنفَّذ يتيمة لاحقًا', () async {
      final p = _Hang();
      final c = ProviderContainer(overrides: [
        adConsentPlatformProvider.overrideWithValue(p),
        adConsentOpCapProvider.overrideWithValue(const Duration(milliseconds: 80)),
      ]);
      addTearDown(c.dispose);
      final n = c.read(adConsentProvider.notifier);
      final first = n.start();
      final second = n.refresh(); // في الطابور خلف الأولى
      await Future.wait([first, second]);
      expect(p.refreshCalls, 1, reason: 'الثانية لم تبدأ فوق native حيّة');
      expect(c.read(adConsentProvider).canRequestAds, isFalse);
      p.hang = false;
      p.lateHang.complete(const AdConsentState(canRequestAds: true));
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(p.refreshCalls, 1, reason: 'لا تنفيذ يتيم لعملية تخلّى عنها منتظرها');
      expect(c.read(adConsentProvider).canRequestAds, isFalse, reason: 'الردّ المتأخر لا يكتب إذنًا');
    });

    test('فشل تقني في التحديث: canRequestAds يرمي (لا يُعامل كعدم موافقة)', () async {
      final p = _Hang();
      final c = ProviderContainer(overrides: [
        adConsentPlatformProvider.overrideWithValue(p),
        adConsentOpCapProvider.overrideWithValue(const Duration(milliseconds: 80)),
      ]);
      addTearDown(c.dispose);
      await expectLater(c.read(adConsentProvider.notifier).canRequestAds(), throwsStateError);
    });

    test('ردّ متأخر لا يغلب اختيارًا أحدث', () async {
      final p = _Hang();
      final c = ProviderContainer(overrides: [
        adConsentPlatformProvider.overrideWithValue(p),
        adConsentOpCapProvider.overrideWithValue(const Duration(milliseconds: 80)),
      ]);
      addTearDown(c.dispose);
      final n = c.read(adConsentProvider.notifier);
      await n.start();
      p.lateHang.complete(const AdConsentState(canRequestAds: false));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      p.hang = false;
      await n.start();
      expect(c.read(adConsentProvider).canRequestAds, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(c.read(adConsentProvider).canRequestAds, isTrue);
    });

    test('showPrivacyOptions لا يعمل لو الخيارات غير مطلوبة', () async {
      final api = _FakeUmp();
      final c = boot(UmpAdConsentPlatform(api));
      final n = c.read(adConsentProvider.notifier);
      await n.start();
      await n.showPrivacyOptions();
      expect(api.log.contains('options'), isFalse);
    });
  });

  group('الطالب: انتظار الموافقة البشرية خارج مهلة التحميل', () {
    final t0 = DateTime(2026, 11, 25, 12, 0);
    setUp(() {
      mizanClock = () => t0;
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });
    tearDown(() => mizanClock = DateTime.now);

    test('نموذج مفتوح أطول من مهلة التحميل: لا فشل ولا طلب إعلان حتى يُحسم، ثم يمرّ', () async {
      final inner = _Inner();
      final hold = Completer<bool>();
      final gate = _Gate(ensure: () => hold.future);
      final c = ProviderContainer(overrides: [
        rewardedAdLoadTimeoutProvider.overrideWithValue(const Duration(milliseconds: 50)),
        rewardedAdGatewayProvider.overrideWithValue(
          ConsentGatedRewardedGateway(inner: inner, gate: gate, configured: () => true),
        ),
      ]);
      addTearDown(c.dispose);
      c.listen(compareUnlockEndsAtProvider, (_, _) {});
      c.read(freshnessClockProvider.notifier).touch();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      RewardedAdOutcome? done;
      final f = c.read(rewardedCompareRequesterProvider).request().then((v) => done = v);
      await Future<void>.delayed(const Duration(milliseconds: 300)); // 6 أضعاف المهلة
      expect(done, isNull, reason: 'لا نتيجة فشل أثناء قراءة المستخدم للنموذج');
      expect(inner.prepares, 0, reason: 'لا طلب إعلان قبل الموافقة');
      hold.complete(true);
      await f;
      expect(inner.prepares, 1);
      expect(done, RewardedAdOutcome.earned);
    });

    test('عطل تقني في بوابة الموافقة: failed (لا consentRequired)، ولا تحميل', () async {
      final inner = _Inner();
      final c = ProviderContainer(overrides: [
        rewardedAdGatewayProvider.overrideWithValue(
          ConsentGatedRewardedGateway(inner: inner, gate: _Gate(throws: true), configured: () => true),
        ),
      ]);
      addTearDown(c.dispose);
      c.listen(compareUnlockEndsAtProvider, (_, _) {});
      c.read(freshnessClockProvider.notifier).touch();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(await c.read(rewardedCompareRequesterProvider).request(), RewardedAdOutcome.failed);
      expect(inner.prepares, 0);
    });

    test('مرحلة موافقة لا ترد أبدًا: يتحرر الزر بـfailed بعد السقف، ولا تحميل لاحقًا', () async {
      final inner = _Inner();
      final never = Completer<bool>();
      final c = ProviderContainer(overrides: [
        rewardedConsentWaitCapProvider.overrideWithValue(const Duration(milliseconds: 100)),
        rewardedAdGatewayProvider.overrideWithValue(
          ConsentGatedRewardedGateway(inner: inner, gate: _Gate(ensure: () => never.future), configured: () => true),
        ),
      ]);
      addTearDown(c.dispose);
      c.listen(compareUnlockEndsAtProvider, (_, _) {});
      c.read(freshnessClockProvider.notifier).touch();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final r = c.read(rewardedCompareRequesterProvider);
      expect(await r.request(), RewardedAdOutcome.failed);
      never.complete(true); // ردّ متأخر جدًا: لا تحميل ولا منح
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(inner.prepares, 0);
      expect(c.read(compareUnlockProvider), isFalse);
      // الزر حرّ: طلب جديد يعمل (الآن يرد البوابة فورًا).
      expect(await r.request(), RewardedAdOutcome.earned);
    });

    test('بلا معرّف وحدة: unavailable (وليس consentRequired)', () async {
      final inner = _Inner();
      final c = ProviderContainer(overrides: [
        rewardedAdGatewayProvider.overrideWithValue(
          ConsentGatedRewardedGateway(inner: inner, gate: _Gate(), configured: () => false),
        ),
      ]);
      addTearDown(c.dispose);
      c.listen(compareUnlockEndsAtProvider, (_, _) {});
      c.read(freshnessClockProvider.notifier).touch();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(await c.read(rewardedCompareRequesterProvider).request(), RewardedAdOutcome.unavailable);
    });

    test('رفض الموافقة: consentRequired بلا تحميل ولا فتح', () async {
      final inner = _Inner();
      final c = ProviderContainer(overrides: [
        rewardedAdGatewayProvider.overrideWithValue(
          ConsentGatedRewardedGateway(inner: inner, gate: _Gate(ensure: () async => false), configured: () => true),
        ),
      ]);
      addTearDown(c.dispose);
      c.listen(compareUnlockEndsAtProvider, (_, _) {});
      c.read(freshnessClockProvider.notifier).touch();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(await c.read(rewardedCompareRequesterProvider).request(), RewardedAdOutcome.consentRequired);
      expect(inner.prepares, 0);
      expect(c.read(compareUnlockProvider), isFalse);
    });
  });
}

class _Flaky implements AdConsentPlatform {
  _Flaky(this.inner, this.fail);
  final AdConsentPlatform inner;
  final bool Function() fail;
  int refreshes = 0;
  @override
  Future<AdConsentState> refresh() async {
    refreshes++;
    if (fail()) throw StateError('x');
    return inner.refresh();
  }

  @override
  Future<AdConsentState> reread() => inner.reread();
  @override
  Future<void> showPrivacyOptions() => inner.showPrivacyOptions();
  @override
  Future<bool> canRequestNow() => inner.canRequestNow();
}

class _Slow implements AdConsentPlatform {
  int calls = 0, running = 0, maxConcurrent = 0;
  final _gates = <Completer<void>>[];
  void release() => _gates.removeAt(0).complete();
  @override
  Future<AdConsentState> refresh() async {
    calls++;
    running++;
    if (running > maxConcurrent) maxConcurrent = running;
    final g = Completer<void>();
    _gates.add(g);
    await g.future;
    running--;
    return const AdConsentState(canRequestAds: true);
  }

  @override
  Future<AdConsentState> reread() async => const AdConsentState(canRequestAds: true);
  @override
  Future<void> showPrivacyOptions() async {}
  @override
  Future<bool> canRequestNow() async => true;
}

class _Hang implements AdConsentPlatform {
  bool hang = true;
  final lateHang = Completer<AdConsentState>();
  int refreshCalls = 0, active = 0, maxActive = 0;
  @override
  Future<AdConsentState> refresh() async {
    refreshCalls++;
    active++;
    if (active > maxActive) maxActive = active;
    try {
      return hang ? await lateHang.future : const AdConsentState(canRequestAds: true);
    } finally {
      active--;
    }
  }
  @override
  Future<AdConsentState> reread() async => const AdConsentState(canRequestAds: true);
  @override
  Future<void> showPrivacyOptions() async {}
  @override
  Future<bool> canRequestNow() async => true;
}
