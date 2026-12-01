import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/entry_hint.dart';
import '../../core/format/numfmt.dart';
import '../../core/money/money.dart';
import '../../data/price_history.dart';
import '../../data/rewarded_ad.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../engines/compare_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../home/ingot_illustration.dart';
import '../widgets/mizan_widgets.dart';

/// أداة «قارن بين تاريخين» (19.10أ): ماضٍ موثق لا توقع.
/// مقفلة بمكافأة إعلانية 12 ساعة — ومنصة الإعلانات غير مربوطة بعد، فزر الفتح
/// يشرح ذلك بصدق بدل محاكاة مشاهدة ناجحة. حتى بعد الفتح، أي تاريخ بلا لقطة
/// موثوقة يُرفض برسالة «مفيش بيانات للتاريخ ده» بلا تقريب صامت.
class CompareScreen extends ConsumerStatefulWidget {
  const CompareScreen({super.key});

  @override
  ConsumerState<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends ConsumerState<CompareScreen> {
  String _assetCode = kAssets.first.code;
  DateTime? _start;
  DateTime? _end;
  final _weightController = TextEditingController();
  bool _loading = false;
  CompareResult? _result;
  DatedPrice? _startPrice;
  DatedPrice? _endPrice;
  String? _missing; // أي تاريخ فقد بياناته

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  String _dateLabel(DateTime? d) =>
      d == null ? tr('اختار التاريخ', 'Choose date') : '${d.day}/${d.month}/${d.year}';

  Future<void> _pickDate(bool isStart) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(2020),
      lastDate: now,
      locale: const Locale('ar'),
    );
    if (picked != null) {
      setState(() {
        if (isStart) {
          _start = picked;
        } else {
          _end = picked;
        }
        _result = null;
        _missing = null;
      });
    }
  }

  /// للاختبارات فقط: تعيين التاريخين برمجيًّا بدل فتح منتقي التاريخ.
  @visibleForTesting
  void debugSetDates(DateTime start, DateTime end) {
    setState(() {
      _start = start;
      _end = end;
      _result = null;
      _missing = null;
    });
  }

  Future<void> _compare() async {
    final start = _start;
    final end = _end;
    if (start == null || end == null) return;
    // A typed weight that is not understood must stop the comparison, not be dropped silently.
    if (entryError(_weightController.text) != null) {
      setState(() {});
      return;
    }
    setState(() {
      _loading = true;
      _result = null;
      _missing = null;
    });
    final history = ref.read(priceHistoryProvider);
    final sp = await history.priceOn(_assetCode, start);
    final ep = await history.priceOn(_assetCode, end);
    if (!mounted) return;
    if (sp == null || ep == null) {
      // تاريخ بلا لقطة موثوقة يُرفض بصراحة — لا تقريب صامت (19.10أ).
      setState(() {
        _loading = false;
        _missing = sp == null && ep == null
            ? tr('مفيش بيانات للتاريخين دول', 'No data for these two dates')
            : sp == null
                ? tr('مفيش بيانات للتاريخ ده: ${_dateLabel(start)}', 'No data for this date: ${_dateLabel(start)}')
                : tr('مفيش بيانات للتاريخ ده: ${_dateLabel(end)}', 'No data for this date: ${_dateLabel(end)}');
      });
      return;
    }
    final w = parseGreaterThanZero(_weightController.text, max: kMaxGramsInput, maxScale: 6);
    setState(() {
      _loading = false;
      _startPrice = sp;
      _endPrice = ep;
      _result = comparePrices(
        startPrice: sp.priceEgpPerGram,
        endPrice: ep.priceEgpPerGram,
        weightGrams: w,
      );
    });
  }

  Future<void> _watchAd() async {
    final outcome = await ref.read(rewardedCompareRequesterProvider).request();
    if (!mounted || outcome == null || outcome == RewardedAdOutcome.earned) return;
    final (title, body) = switch (outcome) {
      RewardedAdOutcome.dismissed => (
          tr('الإعلان اتقفل قبل ما يخلص', 'The ad was closed early'),
          tr('الأداة ما اتفتحتش لأن الإعلان ما خلصش. تقدر تجرب تاني.', 'The tool did not open because the ad did not finish. You can try again.'),
        ),
      RewardedAdOutcome.accountChanged => (
          tr('الحساب اتغير أثناء الإعلان', 'The account changed during the ad'),
          tr('الأداة ما اتفتحتش للحساب الحالي. المكافأة اتحفظت للحساب اللي شاف الإعلان، وترجع لو دخلت عليه تاني خلال الـ 12 ساعة.', 'The tool did not open for the current account. The reward was saved for the account that watched the ad and returns if you sign back in to it within the 12 hours.'),
        ),
      RewardedAdOutcome.failed => (
          tr('مقدرناش نعرض الإعلان', 'We could not show the ad'),
          tr('حصلت مشكلة في تحميل الإعلان، والأداة ما اتفتحتش. جرّب بعد شوية.', 'Something went wrong loading the ad, and the tool did not open. Try again in a bit.'),
        ),
      RewardedAdOutcome.consentRequired => (
          tr('محتاجين موافقتك على الإعلانات', 'Ad consent is needed'),
          tr('الأداة بتفتح بمشاهدة إعلان، ومن غير موافقتك على الإعلانات ما نقدرش نعرضه فالأداة ما اتفتحتش. لو خيار «خيارات الخصوصية للإعلانات» ظاهر في المزيد > القانونية تقدر تغيّر اختيارك منه.', 'The tool opens by watching an ad, and without your consent for ads we cannot show one, so the tool did not open. If "Ad privacy options" is shown under More > Legal, you can change your choice there.'),
        ),
      _ => (
          tr('الإعلانات مش متاحة دلوقتي', 'Ads are not available right now'),
          tr('مفيش إعلان جاهز للعرض أو الإعلانات مش متفعّلة في النسخة دي، فالأداة ما اتفتحتش. مش هنعمل مشاهدة شكلية تفتح الأداة من غير إعلان حقيقي.', 'There is no ad ready to show, or ads are not enabled in this build, so the tool did not open. We will not fake a view to open the tool without a real ad.'),
        ),
    };
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(), child: Text(tr('تمام', 'OK'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unlocked = ref.watch(compareUnlockProvider);
    final endsAt = ref.watch(compareUnlockEndsAtProvider);
    final format = ref.watch(formatProvider);

    return Directionality(
      textDirection: UiLang.dir,
      child: Scaffold(
        appBar: AppBar(title: Text(tr('قارن بين تاريخين', 'Compare two dates'))),
        body: ListView(
          padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 40),
          children: [
            // شريط الصدق الثابت (19.10أ): ماضٍ مش توقع، في كل حالات الشاشة.
            Container(
              padding: const EdgeInsets.all(MizanSpacing.x3),
              decoration: mizanPanelDecoration(p),
              child: Row(
                children: [
                  Mizan3dIcon(name: 'scale', size: 30, fallback: Icon(Icons.history, size: 18, color: p.gold), scaledFallback: Icon(Icons.history, size: 18, color: p.gold)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      tr('أرقام من التاريخ المسجل، ماضٍ مش توقع — من غير «كان الأفضل» ولا توصية\nالتاريخ محفوظ على جهازك بس: مش بيتنسخ احتياطيًّا ومش بيتزامن مع أجهزة تانية، وبيبدأ من أول مرة شغّلت فيها التطبيق.', 'Numbers from recorded history: the past, not a forecast, with no "best choice" and no advice.\nHistory is stored on your device only: it is not backed up or synced to other devices, and it starts the first time you ran the app.'),
                      style: TextStyle(color: p.muted, fontSize: MizanType.s12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
            if (unlocked && endsAt != null)
              Padding(
                padding: const EdgeInsets.only(bottom: MizanSpacing.x3),
                child: Text(
                  tr('الأداة مفتوحة لحد ${format.dateTimeLabel(endsAt)} — بعدها بتتقفل لوحدها من غير خصم ولا رسوم.', 'The tool is open until ${format.dateTimeLabel(endsAt)}, then it closes by itself with no charge or fees.'),
                  style: TextStyle(color: p.muted, fontSize: MizanType.s12),
                ),
              ),
            if (!unlocked) ...[
              MizanCard( margin: const EdgeInsets.all(4),
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr('قارن سعر النهارده بيوم اشتريت فيه', 'Compare today\'s price with the day you bought'),
                          style: TextStyle(color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: MizanSpacing.x2),
                      Text(
                        tr('اختار نوع الذهب وتاريخين، وهتشوف سعر اليومين المسجل فعلًا والفرق بينهم بالجنيه والنسبة — وتقدر تدخل وزن اختياري تشوف أثر الفرق عليه. الأداة بتتفتح 12 ساعة بمشاهدة إعلان واحد اختياري.', 'Choose a gold type and two dates to see the recorded prices for both days and the difference in EGP and percent. You can enter an optional weight to see the effect on it. The tool opens for 12 hours by watching one optional ad.'),
                        style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.6),
                      ),
                      const SizedBox(height: MizanSpacing.x4),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: p.gold, foregroundColor: p.onGold),
                          onPressed: _watchAd,
                          icon: const Icon(Icons.play_circle_outline),
                          label: Text(tr('افتحها بمشاهدة إعلان', 'Open it by watching an ad')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              MizanCard( margin: const EdgeInsets.all(4),
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _assetCode,
                        decoration: InputDecoration(labelText: tr('نوع الأصل', 'Asset type')),
                        items: [
                          for (final a in kAssets)
                            DropdownMenuItem(value: a.code, child: Text(a.label)),
                        ],
                        onChanged: (v) => setState(() {
                          _assetCode = v!;
                          _result = null;
                          _missing = null;
                        }),
                      ),
                      const SizedBox(height: MizanSpacing.x3),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _pickDate(true),
                              // تصغير بدل كسر التاريخ داخل السطر عند العرض الضيق والخط الكبير.
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(tr('من: ${_dateLabel(_start)}', 'From: ${_dateLabel(_start)}'))),
                            ),
                          ),
                          const SizedBox(width: MizanSpacing.x2),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _pickDate(false),
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(tr('إلى: ${_dateLabel(_end)}', 'To: ${_dateLabel(_end)}'))),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: MizanSpacing.x3),
                      TextField(
                        controller: _weightController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          errorText: entryError(_weightController.text),
                          errorMaxLines: 4,
                          // label (لا labelText) حتى يلتف النص لسطرين عند تكبير الخط بدل أن يُقتطع «الجرامات»
                          label: Text(tr('وزن اختياري بالجرامات', 'Optional weight in grams')),
                          hintText: '21',
                        ),
                      ),
                      const SizedBox(height: MizanSpacing.x3),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: p.gold, foregroundColor: p.onGold),
                          onPressed: (_start == null || _end == null || _loading) ? null : _compare,
                          child: Text(_loading ? tr('بندور في السجل...', 'Searching history...') : tr('قارن', 'Compare')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_missing != null) ...[
                const SizedBox(height: MizanSpacing.x3),
                MizanCard( margin: const EdgeInsets.all(4),
                  child: Padding(
                    padding: const EdgeInsets.all(MizanSpacing.x4),
                    child: Row(
                      children: [
                        Icon(Icons.search_off, color: p.muted),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _missing!,
                            style: TextStyle(color: p.text, fontSize: MizanType.s14),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (_result != null) ...[
                const SizedBox(height: MizanSpacing.x3),
                _ResultCard(
                    result: _result!, start: _startPrice!, end: _endPrice!, format: format),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result, required this.start, required this.end, required this.format});

  final CompareResult result;
  final DatedPrice start;
  final DatedPrice end;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    // اتجاه العرض عند دقّة الحقل (عرض فقط؛ القيم الخام لا تتغير): ما يُقرب
    // إلى صفر يُعرض محايدًا بلا إشارة ولا لون اتجاه ولا سهم.
    final diffDs = MizanFormat.displaySign(result.diffEgp, decimals: 0);
    final color = diffDs > 0 ? p.up : diffDs < 0 ? p.down : p.faint;
    // كل مقطع موسوم داخل عازل LTR: الإشارة قبل الأرقام والنسبة بعدها دائمًا.
    final diffSign = diffDs > 0 ? '+' : diffDs < 0 ? '−' : '';
    final diffSpan = ltrIsolate('$diffSign${format.egp(result.diffEgp.abs())}');
    final pct = result.changePct;
    final pctDs = pct == null ? 0 : MizanFormat.displaySign(pct, decimals: 1);
    final pctSign = pctDs > 0 ? '+' : pctDs < 0 ? '−' : '';
    final pctSpan = pct == null
        ? ''
        : ' ${ltrIsolate('($pctSign${format.number(pct.abs(), decimals: 1)}%)')}';
    return MizanCard( margin: const EdgeInsets.all(4),
      child: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // عند الخط الكبير تتكدّس اللقطتان رأسيًّا بدل عمودين متلاصقين يتداخل وصفاهما.
            if (MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3) ...[
              _PointBlock(point: start, format: format),
              const SizedBox(height: MizanSpacing.x3),
              _PointBlock(point: end, format: format),
            ] else
              Row(
                children: [
                  Expanded(child: _PointBlock(point: start, format: format)),
                  const SizedBox(width: MizanSpacing.x3),
                  Expanded(child: _PointBlock(point: end, format: format)),
                ],
              ),
            const SizedBox(height: MizanSpacing.x3),
            Row(
              children: [
                Icon(diffDs > 0 ? Icons.arrow_upward : diffDs < 0 ? Icons.arrow_downward : Icons.remove, color: color, size: 20),
                const SizedBox(width: 6),
                // Flexible: النص يتصغّر/يلتف بدل تجاوز يمين السطر عند الخط الكبير.
                Flexible(
                  child: Text(
                    diffSpan + pctSpan,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ),
                const SizedBox(width: MizanSpacing.x2),
                const EstimatedTag(),
              ],
            ),
            const SizedBox(height: MizanSpacing.x2),
            Text(
              tr('الأرقام دي من لقطات يومية سجّلها الجهاز، تقديرية، مش سعر صايغ ولا سعر معاملة فعلية.', 'These numbers come from daily snapshots the device recorded. They are estimates, not a jeweller\'s price or an actual transaction price.'),
              style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.5),
            ),
            if (result.weightEffectEgp != null) ...[
              const SizedBox(height: MizanSpacing.x2),
              Text(
                tr('أثر الفرق على الوزن اللي دخلته: ${ltrIsolate('${MizanFormat.displaySign(result.weightEffectEgp!, decimals: 0) > 0 ? '+' : MizanFormat.displaySign(result.weightEffectEgp!, decimals: 0) < 0 ? '−' : ''}${format.egp(result.weightEffectEgp!.abs())}')}', 'Effect of the difference on the weight you entered: ${ltrIsolate('${MizanFormat.displaySign(result.weightEffectEgp!, decimals: 0) > 0 ? '+' : MizanFormat.displaySign(result.weightEffectEgp!, decimals: 0) < 0 ? '−' : ''}${format.egp(result.weightEffectEgp!.abs())}')}'),
                style: TextStyle(color: p.muted, fontSize: MizanType.s12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// عمود لقطة واحدة (تاريخ + سعر + ختم مصدر) في بطاقة نتيجة المقارنة.
class _PointBlock extends StatelessWidget {
  const _PointBlock({required this.point, required this.format});

  final DatedPrice point;
  final MizanFormat format;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // تصغير بدل كسر التاريخ داخل السطر عند الخط الكبير.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text('${point.date.day}/${point.date.month}/${point.date.year}',
              style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
        ),
        Text(format.egpExact(point.priceEgpPerGram),
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
        StampBadge(stamp: point.stamp, capturedAt: point.capturedAt, fxAsOf: point.fxAsOf),
      ],
    );
  }
}
