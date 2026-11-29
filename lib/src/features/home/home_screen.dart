import 'ingot_illustration.dart';
import 'dart:math' as math;
import 'package:mizan/src/core/clock.dart';
import '../../core/ui_lang.dart';
import '../../../l10n/strings_ext.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/numfmt.dart';
import '../../data/alerts_providers.dart';
import '../../data/price_history.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';
import 'home_portfolio_card.dart';

/// الشاشة الرئيسية (7.3): بطل عيار 21، بطاقات مختارة، روابط سريعة، ترحيب صغير بلا إيموجي.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(freshBoardProvider);
    final format = ref.watch(formatProvider);
    final p = context.palette;

    return board.when(
      loading: () => const _Skeleton(),
      error: (e, _) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.t.priceLoadError, style: TextStyle(color: p.muted)),
            TextButton(
              onPressed: () => ref.invalidate(priceBoardProvider),
              child: Text(context.t.retry),
            ),
          ],
        ),
      ),
      data: (b) {
        final hero = b['GOLD_21'];
        final fav = ref.watch(settingsProvider).homeAssets;
        final minis = [for (final code in fav) if (b[code] != null) b[code]!];
        return RefreshIndicator(
         onRefresh: () => _refreshBoard(ref),
         child: ListView(
          padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 120),
          children: [
            Text(context.t.homeGreeting,
                style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
            const SizedBox(height: MizanSpacing.x3),
            if (hero != null) _HeroCard(quote: hero, format: format),
            const SizedBox(height: MizanSpacing.x4),
            HomePortfolioCard(board: b),
            const _UnreadAlertsRow(),
            if (minis.isNotEmpty) ...[
              // بطاقة ثانوية واحدة هادئة بفواصل رفيعة (تركيب المرجع: بطل واحد وثانويات أهدأ منه)، بدل خمس بطاقات متطابقة تنافس البطل.
              DecoratedBox(
                key: const ValueKey('home-assets-panel'),
                decoration: mizanPanelDecoration(p),
                child: Material(
                  type: MaterialType.transparency,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.circular(MizanRadii.lg),
                  child: Column(
                    children: [
                      for (var i = 0; i < minis.length; i++) ...[
                        if (i > 0) Divider(color: p.hairline, height: 1),
                        _HomeAssetRow(quote: minis[i], format: format),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: MizanSpacing.x4),
            ],
            const _QuickActions(),
          ],
        ));
      },
    );
  }
}

class _HeroCard extends ConsumerWidget {
  const _HeroCard({required this.quote, required this.format});

  final AssetQuote quote;
  final MizanFormat format;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final series = ref.watch(heroHistoryProvider).asData?.value ?? const <DatedPrice>[];
    // سطح مطفي صلب بحد هادئ (مرجع «Ember»): الذهبي للرقم فقط، بلا تدرج ولا حد ذهبي.
    return MizanLayeredPanel(
      child: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(context.t.heroLabel,
                      style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                ),
                const EstimatedTag(),
              ],
            ),
            const SizedBox(height: MizanSpacing.x2),
            // الرقم الكبير يصغر فقط عند الضيق حتى يبقى «ج» معه في سطر واحد؛ بقية النصوص تحترم مقياس الخط كاملًا.
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: HeroPriceText(
                        text: format.egp(quote.sellEgp ?? quote.rawEgpPerGram!),
                        style: Theme.of(context).textTheme.displayLarge?.copyWith(color: p.gold),
                      ),
                    ),
                  ),
                ),
                // كومة عملات مُصيَّرة: زخرفة فقط، بنفس ارتفاع صف الرقم تقريبًا (بلا نمو في التخطيط).
                if (!mizanLargeText(context))
                  const SizedBox(
                    height: 40,
                    width: 56,
                    child: OverflowBox(maxHeight: 60, maxWidth: 60, child: MizanCoinsMark(size: 60, reflect: true)),
                  ),
              ],
            ),
            const SizedBox(height: MizanSpacing.x1),
            ChangeBadge(changePct: quote.changePct, format: format),
            if (!quote.hidesTradeLines) ...[
              const SizedBox(height: MizanSpacing.x2),
              Text(
                context.t.tradeLines(format.egp(quote.buyEgp!), format.egp(quote.sellEgp!)),
                style: TextStyle(color: p.muted, fontSize: MizanType.s12),
              ),
            ],
            // خط بسيط من لقطات الجهاز الموثوقة نفسها (تبدأ من أول تشغيل). أقل من يومين = لا رسم، بلا تركيب أرقام.
            // السلسلة هي سعر الجرام العالمي المسجّل فقط: لا تُعرض مع عنوان بمصدر آخر (محلي/تجريبي).
            if (quote.stamp == SourceStamp.global && series.length >= 2) ...[
              const SizedBox(height: MizanSpacing.x3),
              HeroSparkline(days: [for (final d in series) (d.date, d.priceEgpPerGram.toDouble())]),
              const SizedBox(height: MizanSpacing.x1),
              Text(
                heroHistoryCaption(series.length),
                style: TextStyle(color: p.faint, fontSize: MizanType.s12),
              ),
            ],
            const SizedBox(height: MizanSpacing.x2),
            StampBadge(
              stamp: quote.stamp,
              stale: quote.stale,
              capturedAt: quote.capturedAt,
              fxAsOf: quote.fxAsOf,
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeAssetRow extends StatelessWidget {
  const _HomeAssetRow({required this.quote, required this.format});

  final AssetQuote quote;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final value = quote.rawEgpPerGram ?? quote.rawEgp;
    // صف مرن بدل ListTile: الاسم يأخذ المتاح ويلتف بكلماته، والسعر يصغر عند الضيق فقط (لا يُقطع حرفًا حرفًا عند خط كبير).
    return MizanRowGroove(child: InkWell(
        onTap: () => context.push('/prices/${quote.asset.code}'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x4, vertical: MizanSpacing.x2),
            child: Builder(builder: (context) {
              // خط كبير: الاسم أعلى والسعر تحته بعرض كامل بدل ترك الاسم بعرض ضئيل بجوار السعر.
              final large = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;
              final name = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(quote.asset.label, style: TextStyle(color: p.text)),
                      Text(
                        ageLabel(quote.capturedAt, mizanNow()),
                        style: TextStyle(color: p.faint, fontSize: MizanType.s12),
                      ),
                    ],
                  );
              final price = FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          value == null ? '—' : format.egp(value, decimals: quote.asset.displayDecimals),
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color: p.text,
                            fontSize: MizanType.s16,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: MizanSpacing.x2),
                        ChangeBadge(changePct: quote.changePct, format: format),
                      ],
                    ),
                  );
              if (large) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    name,
                    const SizedBox(height: MizanSpacing.x1),
                    Align(alignment: AlignmentDirectional.centerStart, child: price),
                  ],
                );
              }
              return Row(children: [
                // أيقونة مجسّمة مُصيَّرة للأصل (زخرفة؛ الاسم والسعر هما الدلالة). بلا صورة مناسبة: أيقونة عادية خافتة
                // بنفس العرض كي تبقى أعمدة الأسعار متحاذية.
                if (Mizan3dIcon.nameForAsset(quote.asset.code) case final iconName?)
                  Mizan3dIcon(name: iconName, size: 32, fallback: const SizedBox(width: 32, height: 32))
                else
                  SizedBox(width: 32, height: 32, child: Icon(Icons.toll_outlined, size: 20, color: p.faint)),
                const SizedBox(width: MizanSpacing.x3),
                Expanded(child: name),
                const SizedBox(width: MizanSpacing.x2),
                Flexible(child: price),
              ]);
            }),
          ),
        ),
    ));
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ListView(
      padding: const EdgeInsets.all(MizanSpacing.x4),
      children: [
        // هياكل بأشكال التركيب الحقيقي: بطل ثم بطاقة قائمة الأصول الواحدة.
        for (final h in [180.0, 320.0])
          MizanCard(
            child: Container(
              height: h,
              margin: const EdgeInsets.all(MizanSpacing.x4),
              decoration: BoxDecoration(
                color: p.surface2,
                borderRadius: BorderRadius.circular(MizanRadii.sm),
              ),
            ),
          ),
      ],
    );
  }
}

/// اختصارات سريعة دائرية (تركيب المرجع): كل اختصار وجهة موجودة فعلًا في التطبيق، بلا أرقام.
class _QuickActions extends StatelessWidget {
  const _QuickActions();

  @override
  Widget build(BuildContext context) {
    // Wrap بدل Row: عند الخط الكبير أو العرض الضيق تنزل الاختصارات لسطر ثانٍ بدل الفيضان.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      runSpacing: MizanSpacing.x2,
      children: [
        _QuickAction(icon: Icons.add, label: context.t.qaAddGold, route: '/wallet', primary: true),
        _QuickAction(icon: Icons.notifications_outlined, label: context.t.qaAlert, route: '/alerts', assetIcon: 'bell'),
        _QuickAction(icon: Icons.volunteer_activism_outlined, label: context.t.qaZakat, route: '/zakat', assetIcon: 'crescent'),
        _QuickAction(icon: Icons.compare_arrows, label: context.t.qaCompare, route: '/compare', assetIcon: 'scale'),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, required this.route, this.primary = false, this.assetIcon});

  final IconData icon;
  final String label;
  final String route;
  final bool primary;

  /// اسم أيقونة مجسّمة اختيارية؛ لا تُستعمل على الخلفية الذهبية (primary) كي لا يصير ذهب على ذهب.
  final String? assetIcon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // وجهات التبويبات تُفتح بـ go (لا تتكدس)، والشاشات الفرعية بـ push ليرجع المستخدم للرئيسية.
    void open() => (route == '/wallet' || route == '/alerts') ? context.go(route) : context.push(route);
    return Semantics(
      button: true,
      label: label,
      onTap: open,
      child: ExcludeSemantics(
        child: InkWell(
          borderRadius: BorderRadius.circular(MizanRadii.lg),
          onTap: open,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 72, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: MizanSpacing.x1),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary ? p.gold : p.surface,
                      border: primary ? null : Border.all(color: p.hairline),
                    ),
                    child: assetIcon != null && !primary
                        ? Center(
                            child: Mizan3dIcon(
                              name: assetIcon!,
                              size: 28,
                              fallback: Icon(icon, size: 24, color: p.gold),
                              scaledFallback: Icon(icon, size: 24, color: p.gold),
                            ),
                          )
                        : Icon(icon, size: 24, color: primary ? p.onGold : p.gold),
                  ),
                  const SizedBox(height: MizanSpacing.x1),
                  Text(label, style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// مؤشر تنبيهات غير مقروءة: يظهر فقط لو فيه أحداث فعلية لم تُعلَّم كمقروءة، ويفتح تبويب «اتفعلت».
class _UnreadAlertsRow extends ConsumerWidget {
  const _UnreadAlertsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = (ref.watch(alertEventsProvider).value ?? const []).where((e) => !e.read).length;
    if (n == 0) return const SizedBox.shrink();
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: MizanSpacing.x2, bottom: MizanSpacing.x2),
      child: MizanCard(
        child: InkWell(
          borderRadius: BorderRadius.circular(MizanRadii.lg),
          onTap: () => context.go('/alerts?tab=fired'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: MizanSpacing.x4, vertical: MizanSpacing.x2),
              child: Row(
                children: [
                  Icon(Icons.circle, size: 10, color: p.gold),
                  const SizedBox(width: MizanSpacing.x3),
                  Expanded(
                    child: Text(context.t.newAlerts(n),
                        style: TextStyle(color: p.text, fontSize: MizanType.s14)),
                  ),
                  Icon(UiLang.chevron, color: p.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// سحب للتحديث: يعيد جلب اللوحة عبر نفس المزود (حدود المصدر وتراجع 429 داخله)، ويبقي آخر قيمة عند الفشل.
Future<void> _refreshBoard(WidgetRef ref) async {
  ref.invalidate(priceBoardProvider);
  try {
    await ref.read(priceBoardProvider.future);
  } catch (_) {
    // الخطأ يظهر في حالة الشاشة نفسها.
  }
}


/// لقطات سعر جرام عيار 21 المسجلة على الجهاز (من الأقدم للأحدث). فارغة قبل التراكم أو عند الخطأ.
final heroHistoryProvider = FutureProvider<List<DatedPrice>>((ref) {
  // يُعاد التقييم مع كل لوحة جديدة: التسجيل يحدث داخل اشتقاق اللوحة، فتظهر اللقطة الجديدة بلا إعادة تشغيل.
  ref.watch(priceBoardProvider);
  return ref.watch(priceHistoryProvider).series('GOLD_21');
});

String _arDays(int n) => tr(n == 1 ? 'يوم واحد' : n == 2 ? 'يومان' : n <= 10 ? '$n أيام' : '$n يومًا', n == 1 ? '1 day' : '$n days');

/// عدد الأيام المسجّلة فعلًا (لا المدة المنقضية): الفجوات تظهر كانقطاع في الخط.
String heroHistoryCaption(int savedDays) => tr('سعر جرام عيار 21 العالمي · الأيام المسجّلة على جهازك: ${_arDays(savedDays)}', 'Global 21K per-gram price · $savedDays saved ${savedDays == 1 ? 'day' : 'days'} on this device');

/// خط ذهبي رفيع بلا محاور ولا أرقام. المحور الأفقي بالتاريخ الفعلي (لا بالترتيب)، وأي فجوة يوم
/// أو أكثر تقطع الخط ولا تُوصَل (كقاعدة «HistoryChart»)؛ النقطة المعزولة تُرسم نقطة. LTR دائمًا.
class HeroSparkline extends StatefulWidget {
  const HeroSparkline({super.key, required this.days});
  final List<(DateTime, double)> days;

  @override
  State<HeroSparkline> createState() => _HeroSparklineState();
}

class _HeroSparklineState extends State<HeroSparkline> with SingleTickerProviderStateMixin {
  // أول رسم يظهر مكتملًا (لا وميض افتتاحي ولا فرق لقطات في الاختبارات)؛ الحركة فقط
  // عند تغيّر السلسلة فعلًا: انتقال متصالب بين الرسم القديم والجديد (MizanMotion.chartDraw).
  List<(DateTime, double)>? _prev;
  late final AnimationController _fade = AnimationController(vsync: this, duration: MizanMotion.chartDraw, value: 1);

  static bool _sameSeries(List<(DateTime, double)> a, List<(DateTime, double)> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].$1 != b[i].$1 || a[i].$2 != b[i].$2) return false;
    }
    return true;
  }

  @override
  void didUpdateWidget(HeroSparkline oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameSeries(oldWidget.days, widget.days)) {
      final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (reduce) {
        _fade.value = 1;
        _prev = null;
      } else if (_fade.isAnimating) {
        // تغيّر ثانٍ أثناء انتقال: لا قفزة — الهدف الجديد يُلتقط تلقائيًا والانتقال الجاري يكمل نحوه.
      } else {
        _prev = oldWidget.days;
        _fade.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // الخط يتبع مقياس نص المستخدم (الحد الأدنى 12) ويتسع تخطيط الرسم معه.
    final k = (MediaQuery.textScalerOf(context).scale(12) / 12).clamp(1.0, double.infinity).toDouble();
    final up = widget.days.last.$2 >= widget.days.first.$2;
    final axisStyle = DefaultTextStyle.of(context).style.copyWith(color: p.faint, fontSize: 12 * k, height: 1, fontWeight: FontWeight.w400);
    return Semantics(
      label: tr('رسم سعر جرام عيار 21 العالمي من الأيام المسجّلة على الجهاز، ${_arDays(widget.days.length)}، ${up ? 'اتجاه صاعد' : 'اتجاه هابط'}',
          'Global 21K per-gram price from days saved on this device, ${widget.days.length} saved ${widget.days.length == 1 ? 'day' : 'days'}, ${up ? 'trending up' : 'trending down'}'),
      child: ExcludeSemantics(
        child: SizedBox(
          // رسم أوضح وأطول داخل بطاقة البطل: الرسم هو المحتوى المهيمن كمرجع Ember (الرقم فوق رسم كبير).
          height: 172 * k,
          width: double.infinity,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: AnimatedBuilder(
              animation: _fade,
              builder: (context, _) {
                final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
                final t = reduce ? 1.0 : MizanMotion.ease.transform(_fade.value);
                final prev = _prev;
                if (t >= 1 || prev == null) {
                  return CustomPaint(painter: _SparkPainter(widget.days, p.gold, p.hairline, axisStyle, k, light: Theme.of(context).brightness == Brightness.light));
                }
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Opacity(opacity: 1 - t, child: CustomPaint(painter: _SparkPainter(prev, p.gold, p.hairline, axisStyle, k, drawAxes: false, light: Theme.of(context).brightness == Brightness.light))),
                    Opacity(opacity: t, child: CustomPaint(painter: _SparkPainter(widget.days, p.gold, p.hairline, axisStyle, k, drawAxes: false, light: Theme.of(context).brightness == Brightness.light))),
                    // المحاور فوق الطبقتين بعتامة كاملة دائمًا — لا تختفي التسميات عند بدء الانتقال.
                    CustomPaint(painter: _SparkPainter(widget.days, p.gold, p.hairline, axisStyle, k, drawCurves: false, light: Theme.of(context).brightness == Brightness.light)),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// رقم سعر البطل: يلمع لمعانًا ذهبيًا خفيفًا عند تغيّر القيمة فقط (MizanMotion.priceFlash)،
/// أول عرض بلا لمعان، ويُحترم تقليل الحركة.
class HeroPriceText extends StatefulWidget {
  const HeroPriceText({super.key, required this.text, required this.style});
  final String text;
  final TextStyle? style;

  @override
  State<HeroPriceText> createState() => _HeroPriceTextState();
}

class _HeroPriceTextState extends State<HeroPriceText> with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(vsync: this, duration: MizanMotion.priceFlash, value: 1);

  @override
  void didUpdateWidget(HeroPriceText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
      if (reduce) {
        _flash.value = 1;
      } else {
        _flash.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.style;
    final gold = base?.color ?? context.palette.gold;
    // اللمعان يحافظ على التباين: أفتح في الداكن، أغمق في الفاتح.
    final hsl = HSLColor.fromColor(gold);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final peak = dark
        ? hsl.withLightness((hsl.lightness + 0.16).clamp(0.0, 1.0)).toColor()
        : hsl.withLightness((hsl.lightness * 0.80).clamp(0.0, 1.0)).toColor();
    return AnimatedBuilder(
      animation: _flash,
      builder: (context, _) {
        final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
        final t = reduce ? 1.0 : Curves.easeOut.transform(_flash.value);
        final color = t >= 1 ? gold : (Color.lerp(peak, gold, t) ?? gold);
        return Text(widget.text, textDirection: TextDirection.ltr, style: base?.copyWith(color: color));
      },
    );
  }
}

/// تسميات المحور: القيم المسجّلة الفعلية فقط (أعلى/أدنى)، وقيمة واحدة إن كانت السلسلة ثابتة.
List<String> heroAxisLabels(List<double> v) {
  String num(double x, int dec) {
    final fixed = x.toStringAsFixed(dec);
    final parts = fixed.split('.');
    final t = parts[0];
    final b = StringBuffer();
    for (var k = 0; k < t.length; k++) {
      if (k > 0 && (t.length - k) % 3 == 0 && t[k - 1] != '-') b.write(',');
      b.write(t[k]);
    }
    return parts.length > 1 ? '$b.${parts[1]}' : '$b';
  }
  final lo = v.reduce((a, b) => a < b ? a : b), hi = v.reduce((a, b) => a > b ? a : b);
  if (hi - lo < 1e-9) return [num(hi, hi == hi.roundToDouble() ? 0 : 2)];
  // لا تُكتب قيمتان متطابقتان لخط غير ثابت: ارفع الدقة حتى تتمايزا.
  for (final dec in [0, 1, 2, 3]) {
    final h = num(hi, dec), l = num(lo, dec);
    if (h != l) return [h, l];
  }
  return [num(hi, 4), num(lo, 4)];
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.days, this.line, this.base, this.labelStyle, this.k, {this.drawAxes = true, this.drawCurves = true, this.light = false});
  final List<(DateTime, double)> days;
  final Color line, base;
  final TextStyle labelStyle;
  final double k;
  // أثناء الانتقال: المحاور طبقة واحدة ثابتة كاملة العتامة (لا وميض تسميات)، والمنحنيات فقط تتلاشى.
  final bool drawAxes, drawCurves, light;

  static int _dayNum(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  /// منحنى أحادي الاتجاه (Fritsch-Carlson): لا يتجاوز القيم المسجّلة ولا يخترع قمة أو قاع.
  static Path _monotone(List<Offset> p) {
    final path = Path()..moveTo(p.first.dx, p.first.dy);
    final n = p.length;
    final d = [for (var i = 0; i < n - 1; i++) (p[i + 1].dy - p[i].dy) / (p[i + 1].dx - p[i].dx)];
    final m = List<double>.filled(n, 0);
    m[0] = d.first;
    m[n - 1] = d.last;
    for (var i = 1; i < n - 1; i++) {
      m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2;
    }
    for (var i = 0; i < n - 1; i++) {
      if (d[i] == 0) {
        m[i] = 0;
        m[i + 1] = 0;
        continue;
      }
      final a = m[i] / d[i], b = m[i + 1] / d[i];
      final h = a * a + b * b;
      if (h > 9) {
        final t = 3 / math.sqrt(h);
        m[i] = t * a * d[i];
        m[i + 1] = t * b * d[i];
      }
    }
    for (var i = 0; i < n - 1; i++) {
      final dx = (p[i + 1].dx - p[i].dx) / 3;
      path.cubicTo(p[i].dx + dx, p[i].dy + m[i] * dx, p[i + 1].dx - dx, p[i + 1].dy - m[i + 1] * dx, p[i + 1].dx, p[i + 1].dy);
    }
    return path;
  }

  void _label(Canvas c, String t, Offset o, {bool right = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(right ? o.dx - tp.width : o.dx, o.dy - tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final vals = [for (final d in days) d.$2];
    final realLo = vals.reduce((a, b) => a < b ? a : b), realHi = vals.reduce((a, b) => a > b ? a : b);
    var lo = realLo, hi = realHi;
    final flat = hi - lo < 1e-9;
    // التمديد للتخطيط فقط؛ الأرقام المكتوبة دائمًا القيم المسجّلة الفعلية.
    if (flat) { lo -= 1; hi += 1; }
    // شريط انعكاس تحت خط الأساس كإيماءة مرجع Ember (صدى الخط الحقيقي فقط، بلا بيانات مختلقة):
    // الرسم يُرفع داخل نفس الارتفاع الكلي فلا يتغير تخطيط البطاقة، وتبقى تسميات التاريخ أسفل الانعكاس.
    const reflFrac = 0.30;
    final top = 26.0 * k;
    // شريط الانعكاس نسبة من ارتفاع الرسم الفعلي (لا ثابت) حتى يتبع أي ارتفاع للودجت.
    final reflBand = size.height * reflFrac;
    final bottom = 18.0 * k + reflBand;
    double w(String t) => (TextPainter(text: TextSpan(text: t, style: labelStyle), textDirection: TextDirection.ltr)..layout()).width;
    // عرض العمود = أعرض تسمية فعلية (بحد أدنى للرسم 40% من العرض).
    final unit = tr('ج/جم', 'EGP/g');
    final widest = [unit, ...heroAxisLabels(vals)].map(w).reduce((a, b) => a > b ? a : b);
    final gutter = (widest + 8 * k).clamp(0.0, size.width * 0.6).toDouble();
    final plotH = size.height - top - bottom;
    // خطوط شبكة خافتة (ثلاثة) كالمرجع؛ القيمتان الحدّيتان الفعليتان فقط تُكتبان.
    if (drawAxes) {
      final grid = Paint()..color = base.withValues(alpha: 0.28)..strokeWidth = 0.6;
      for (var g = 0; g < 3; g++) {
        final y = top + plotH * g / 2;
        canvas.drawLine(Offset(gutter, y), Offset(size.width, y), grid);
      }
    }
    final d0 = _dayNum(days.first.$1);
    final span = (_dayNum(days.last.$1) - d0).clamp(1, 1 << 30);
    Offset at(int i) => Offset(
          gutter + (size.width - gutter - 4) * (_dayNum(days[i].$1) - d0) / span,
          top + plotH * (1 - (days[i].$2 - lo) / (hi - lo)),
        );
    final stroke = Paint()..color = line..style = PaintingStyle.stroke..strokeWidth = 2.6..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round;
    final glow = Paint()
      ..color = line.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final dot = Paint()..color = line;
    var i = 0;
    while (drawCurves && i < days.length) {
      var j = i;
      while (j + 1 < days.length && _dayNum(days[j + 1].$1) - _dayNum(days[j].$1) == 1) {
        j++;
      }
      if (j == i) {
        canvas.drawCircle(at(i), 2.5, dot);
      } else {
        final pts = [for (var k = i; k <= j; k++) at(k)];
        final curve = _monotone(pts);
        // الانعكاس: نفس النقاط منعكسة حول خط الأساس، باهتة وتتلاشى نزولًا داخل الشريط فقط.
        final yb = top + plotH;
        final reflPts = [for (final p in pts) Offset(p.dx, 2 * yb - p.dy)];
        final reflCurve = _monotone(reflPts);
        canvas.save();
        canvas.clipRect(Rect.fromLTWH(0, yb, size.width, reflBand));
        {
          canvas.drawPath(
            reflCurve,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [line.withValues(alpha: light ? 0.14 : 0.28), line.withValues(alpha: 0)],
              ).createShader(Rect.fromLTWH(0, yb, size.width, reflBand)));
        }
        canvas.restore();
        final area = Path.from(curve)
          ..lineTo(pts.last.dx, top + plotH)
          ..lineTo(pts.first.dx, top + plotH)
          ..close();
        canvas.drawPath(
            area,
            Paint()
              ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [line.withValues(alpha: 0.28), line.withValues(alpha: 0)])
                  .createShader(Rect.fromLTWH(0, top, size.width, plotH)));
        // عمق الشريط: ظل سقوط تحت الخط وحافة لمعان رفيعة فوقه (ملمس أنبوب ذهبي مبثوق).
        canvas.drawPath(
            curve.shift(Offset(0, 3.5 * k)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = light ? const Color(0x1F000000) : const Color(0x66000000)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
        canvas.drawPath(curve, glow);
        canvas.drawPath(curve, stroke);
        canvas.drawPath(
            curve.shift(const Offset(0, -0.7)),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 0.9
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = const Color(0x59FFF3C4));
        canvas.drawCircle(pts.last, 3, dot);
      }
      i = j + 1;
    }
    if (drawAxes) {
      _label(canvas, unit, Offset(0, 6 * k));
      if (flat) {
        _label(canvas, heroAxisLabels(vals).first, Offset(0, top + plotH / 2));
      } else {
        _label(canvas, heroAxisLabels(vals).first, Offset(0, top));
        _label(canvas, heroAxisLabels(vals).last, Offset(0, top + plotH));
      }
      final y0 = days.first.$1, y1 = days.last.$1;
      final withYear = y0.year != y1.year;
      String fmt(DateTime d) => withYear ? '${d.year}/${d.month}/${d.day}' : '${d.month}/${d.day}';
      _label(canvas, fmt(y0), Offset(gutter, size.height - 7 * k));
      _label(canvas, fmt(y1), Offset(size.width, size.height - 7 * k), right: true);
    }
  }

  @override
  bool shouldRepaint(_SparkPainter o) =>
      o.days != days ||
      o.line != line ||
      o.base != base ||
      o.labelStyle != labelStyle ||
      o.k != k ||
      o.drawAxes != drawAxes ||
      o.drawCurves != drawCurves;
}
