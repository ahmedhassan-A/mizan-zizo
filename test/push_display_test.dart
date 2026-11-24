import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/push_display.dart';

class _Sink implements NoticeSink {
  final shown = <AlertNotice>[];
  @override
  Future<void> show(AlertNotice n) async => shown.add(n);
}

void main() {
  final ok = {'kind': 'alert', 'uid': 'u1', 'rule': 'r1', 'asset': 'GOLD_21'};

  test('يعرض فقط للحساب الداخل المطابق وبأصل معروف', () {
    final n = decideAlertNotice(ok, 'u1')!;
    expect(n.title, contains('عيار 21'));
    expect(n.payload, 'alert:GOLD_21');
    expect(n.body.contains(RegExp(r'\d')), isFalse, reason: 'لا رقم سعر مفبرك في النص');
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

  test('حمولة النقر تُتحقق بالكتالوج', () {
    expect(tapTargetAsset('alert:GOLD_21'), 'GOLD_21');
    expect(tapTargetAsset('alert:../../admin'), isNull);
    expect(tapTargetAsset('x:GOLD_21'), isNull);
    expect(tapTargetAsset(null), isNull);
  });
}
