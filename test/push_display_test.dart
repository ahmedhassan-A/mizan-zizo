import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/push_display.dart';

class _Sink implements NoticeSink {
  final shown = <AlertNotice>[];
  @override
  Future<void> show(AlertNotice n) async => shown.add(n);
  final cancelled = <int>[];
  var cancelAllCalls = 0;
  @override
  Future<void> cancel(int id) async => cancelled.add(id);
  @override
  Future<void> cancelAll() async => cancelAllCalls++;
}

void main() {
  final ok = {'kind': 'alert', 'uid': 'u1', 'rule': 'r1', 'asset': 'GOLD_21'};

  test('يعرض فقط للحساب الداخل المطابق وبأصل معروف', () {
    final n = decideAlertNotice(ok, 'u1')!;
    expect(n.title, contains('عيار 21'));
    expect(n.payload, 'alert:GOLD_21');
    expect(n.body.contains(RegExp(r'\d')), isFalse, reason: 'لا رقم سعر مفبرك في النص');
  });

  test('English notice comes from the explicit persisted-locale flag, not UiLang', () async {
    final n = decideAlertNotice(ok, 'u1', english: true)!;
    expect(n.title, startsWith('Price alert:'));
    expect(n.title, isNot(contains(RegExp(r'[\u0600-\u06FF]'))));
    expect(n.body, isNot(contains(RegExp(r'[\u0600-\u06FF]'))));
    expect(n.body.contains(RegExp(r'\d')), isFalse);
    expect(n.payload, 'alert:GOLD_21');
    final sink = _Sink();
    await handleBackgroundData(ok, sink: sink, readUid: () async => 'u1', readEnglish: () async => true);
    expect(sink.shown.single.title, startsWith('Price alert:'));
    final ar = _Sink();
    await handleBackgroundData(ok, sink: ar, readUid: () async => 'u1', readEnglish: () async => false);
    expect(ar.shown.single.title, contains('تنبيه سعر'));
  });

  test('إسقاط: حساب مختلف، بلا حساب، نوع غير alert، أصل مجهول، قاعدة فارغة/طويلة', () {
    expect(decideAlertNotice(ok, 'u2'), isNull);
    expect(decideAlertNotice(ok, null), isNull);
    expect(decideAlertNotice({...ok, 'kind': 'confirm'}, 'u1'), isNull);
    expect(decideAlertNotice({...ok, 'asset': 'EVIL'}, 'u1'), isNull);
    expect(decideAlertNotice({...ok, 'rule': ''}, 'u1'), isNull);
    expect(decideAlertNotice({...ok, 'rule': 'x' * 65}, 'u1'), isNull);
    expect(decideAlertNotice({'kind': 'alert', 'asset': 'GOLD_21', 'rule': 'r'}, 'u1'), isNull);
  });

  test('المعالج الخلفي: يعرض عند المطابقة، لا يعرض عند علامة ممسوحة/مختلفة، ويبتلع الأخطاء', () async {
    final s = _Sink();
    await handleBackgroundData(ok, sink: s, readUid: () async => 'u1');
    expect(s.shown.length, 1);
    await handleBackgroundData(ok, sink: s, readUid: () async => null);
    await handleBackgroundData(ok, sink: s, readUid: () async => 'other');
    expect(s.shown.length, 1);
    await handleBackgroundData(ok, sink: s, readUid: () async => throw Exception('storage'));
    expect(s.shown.length, 1);
  });

  test('سباق الخروج: العلامة تُمسح/تتغير أثناء العرض → الإشعار يُسحب', () async {
    final s = _Sink();
    var calls = 0;
    await handleBackgroundData(ok, sink: s, readUid: () async => calls++ == 0 ? 'u1' : null);
    expect(s.shown.length, 1);
    expect(s.cancelled, [s.shown.single.id]);
    final s2 = _Sink();
    calls = 0;
    await handleBackgroundData(ok, sink: s2, readUid: () async => calls++ == 0 ? 'u1' : 'u2');
    expect(s2.cancelled.length, 1);
    final s3 = _Sink();
    await handleBackgroundData(ok, sink: s3, readUid: () async => 'u1');
    expect(s3.cancelled, isEmpty);
  });

  test('الخروج/الحذف: clearDisplayedNotices يسحب الكل ولا يرمي', () async {
    final s = _Sink();
    await clearDisplayedNotices(sink: s);
    expect(s.cancelAllCalls, 1);
    await clearDisplayedNotices(sink: _ThrowSink());
  });

  test('حمولة النقر تُتحقق بالكتالوج', () {
    expect(tapTargetAsset('alert:GOLD_21'), 'GOLD_21');
    expect(tapTargetAsset('alert:../../admin'), isNull);
    expect(tapTargetAsset('x:GOLD_21'), isNull);
    expect(tapTargetAsset(null), isNull);
  });
}

class _ThrowSink extends _Sink {
  @override
  Future<void> cancelAll() async => throw Exception('plugin');
}
