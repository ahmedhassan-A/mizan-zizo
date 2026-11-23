import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../core/format/numfmt.dart';
import '../../data/price_history.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../engines/compare_engine.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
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
      d == null ? 'اختار التاريخ' : '${d.day}/${d.month}/${d.year}';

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
            ? 'مفيش بيانات للتاريخين دول'
            : sp == null
                ? 'مفيش بيانات للتاريخ ده: ${_dateLabel(start)}'
                : 'مفيش بيانات للتاريخ ده: ${_dateLabel(end)}';
      });
      return;
    }
    final w = Decimal.tryParse(_weightController.text.trim());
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

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final unlocked = ref.watch(compareUnlockProvider);
    final endsAt = ref.watch(compareUnlockEndsAtProvider);
    final format = ref.watch(formatProvider);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('قارن بين تاريخين')),
        body: ListView(
          padding: const EdgeInsets.all(MizanSpacing.x4).copyWith(bottom: 40),
          children: [
            // شريط الصدق الثابت (19.10أ): ماضٍ مش توقع، في كل حالات الشاشة.
            Container(
              padding: const EdgeInsets.all(MizanSpacing.x3),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.history, size: 18, color: p.gold),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'أرقام من التاريخ المسجل، ماضٍ مش توقع — من غير «كان الأفضل» ولا توصية\nالتاريخ محفوظ على جهازك بس: مش بيتنسخ احتياطيًّا ومش بيتزامن مع أجهزة تانية، وبيبدأ من أول مرة شغّلت فيها التطبيق.',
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
                  'الأداة مفتوحة لحد ${format.dateTimeLabel(endsAt)} — بعدها بتتقفل لوحدها من غير خصم ولا رسوم.',
                  style: TextStyle(color: p.muted, fontSize: MizanType.s12),
                ),
              ),
            if (!unlocked) ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('قارن سعر النهارده بيوم اشتريت فيه',
                          style: TextStyle(color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: MizanSpacing.x2),
                      Text(
                        'اختار نوع الذهب وتاريخين، وهتشوف سعر اليومين المسجل فعلًا والفرق بينهم بالجنيه والنسبة — وتقدر تدخل وزن اختياري تشوف أثر الفرق عليه. الأداة بتتفتح 12 ساعة بمشاهدة إعلان واحد اختياري.',
                        style: TextStyle(color: p.muted, fontSize: MizanType.s14, height: 1.6),
                      ),
                      const SizedBox(height: MizanSpacing.x4),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: p.gold, foregroundColor: p.onGold),
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('الإعلانات لسه مش مربوطة'),
                              content: const Text(
                                'فتح الأداة بالإعلانات هيشتغل لما منصة الإعلانات تتربط فعلًا. مش هنعمل مشاهدة شكلية تفتح الأداة من غير إعلان حقيقي.',
                              ),
                              actions: [
                                TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('تمام')),
                              ],
                            ),
                          ),
                          icon: const Icon(Icons.play_circle_outline),
                          label: const Text('افتحها بمشاهدة إعلان'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ] else ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(MizanSpacing.x4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _assetCode,
                        decoration: const InputDecoration(labelText: 'نوع الأصل'),
                        items: [
                          for (final a in kAssets)
                            DropdownMenuItem(value: a.code, child: Text(a.nameAr)),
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
                              child: Text('من: ${_dateLabel(_start)}'),
                            ),
                          ),
                          const SizedBox(width: MizanSpacing.x2),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _pickDate(false),
                              child: Text('إلى: ${_dateLabel(_end)}'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: MizanSpacing.x3),
                      TextField(
                        controller: _weightController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: 'وزن اختياري بالجرامات',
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
                          child: Text(_loading ? 'بندور في السجل...' : 'قارن'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_missing != null) ...[
                const SizedBox(height: MizanSpacing.x3),
                Card(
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
    final color = result.rose ? p.up : p.down;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${start.date.day}/${start.date.month}/${start.date.year}',
                          style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                      Text(format.egpExact(start.priceEgpPerGram),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                      StampBadge(stamp: start.stamp, capturedAt: start.capturedAt, fxAsOf: start.fxAsOf),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${end.date.day}/${end.date.month}/${end.date.year}',
                          style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                      Text(format.egpExact(end.priceEgpPerGram),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                      StampBadge(stamp: end.stamp, capturedAt: end.capturedAt, fxAsOf: end.fxAsOf),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: MizanSpacing.x3),
            Row(
              children: [
                Icon(result.rose ? Icons.arrow_upward : Icons.arrow_downward, color: color, size: 20),
                const SizedBox(width: 6),
                Text(
                  '${result.diffEgp >= Decimal.zero ? '+' : ''}${format.egp(result.diffEgp)}'
                  '${result.changePct == null ? '' : ' (${result.changePct! >= Decimal.zero ? '+' : ''}${format.number(result.changePct!, decimals: 1)}%)'}',
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                const SizedBox(width: MizanSpacing.x2),
                const EstimatedTag(),
              ],
            ),
            const SizedBox(height: MizanSpacing.x2),
            Text(
              'الأرقام دي من لقطات يومية سجّلها الجهاز، تقديرية، مش سعر صايغ ولا سعر معاملة فعلية.',
              style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.5),
            ),
            if (result.weightEffectEgp != null) ...[
              const SizedBox(height: MizanSpacing.x2),
              Text(
                'أثر الفرق على الوزن اللي دخلته: ${result.weightEffectEgp! >= Decimal.zero ? '+' : ''}${format.egp(result.weightEffectEgp!)}',
                style: TextStyle(color: p.muted, fontSize: MizanType.s12),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
