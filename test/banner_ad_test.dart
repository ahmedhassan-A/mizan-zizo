import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mizan/src/data/ad_consent.dart';
import 'package:mizan/src/data/banner_ad.dart';

class _H implements BannerHandle {
  bool disposed = false;
  @override
  Widget get widget => const SizedBox(key: Key('ad'));
  @override
  double get height => 50;
  @override
  void dispose() => disposed = true;
}

class _Gw implements BannerGateway {
  _Gw(this.h);
  final BannerHandle? h;
  int loads = 0;
  @override
  Future<BannerHandle?> load(double width) async {
    loads++;
    return h;
  }
}

Widget _app(List<Override> o) => ProviderScope(overrides: o, child: const Directionality(textDirection: TextDirection.ltr, child: Align(alignment: Alignment.topLeft, child: SlimBanner())));
AdConsentGate _gate(bool ok) => FnAdConsentGate(() async => ok, () async => ok);

void main() {
  testWidgets('no gateway: nothing, no space', (t) async {
    await t.pumpWidget(_app([]));
    await t.pump();
    expect(t.getSize(find.byType(SlimBanner)).height, 0);
  });
  testWidgets('consent denied: gateway never asked', (t) async {
    final g = _Gw(_H());
    await t.pumpWidget(_app([bannerGatewayProvider.overrideWithValue(g), bannerConsentGateProvider.overrideWithValue(_gate(false))]));
    await t.pump();
    expect(g.loads, 0);
    expect(find.byKey(const Key('ad')), findsNothing);
  });
  testWidgets('load fails: no space reserved', (t) async {
    final g = _Gw(null);
    await t.pumpWidget(_app([bannerGatewayProvider.overrideWithValue(g), bannerConsentGateProvider.overrideWithValue(_gate(true))]));
    await t.pump();
    await t.pump();
    expect(g.loads, 1);
    expect(t.getSize(find.byType(SlimBanner)).height, 0);
  });
  testWidgets('loaded: shown, disposed with the page', (t) async {
    final h = _H();
    await t.pumpWidget(_app([bannerGatewayProvider.overrideWithValue(_Gw(h)), bannerConsentGateProvider.overrideWithValue(_gate(true))]));
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('ad')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    expect(h.disposed, isTrue);
  });
}
