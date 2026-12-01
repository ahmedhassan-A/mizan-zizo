import 'package:mizan/src/core/clock.dart';
import '../../core/ui_lang.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'zakat_pdf.dart' show kZakatHawlNote, kZakatUnderReview;
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format/numfmt.dart';
import '../../data/settings.dart';
import '../../engines/zakat_engine.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

/// جملة الأساس الشرعي الثابتة على البطاقة (نص الزكاة المعتمد 7.6).
String get kZakatShareBasisLine =>
    tr('النصاب 85 جم ذهب خالص (عيار 24) — إسلام ويب. الخلاف موثق: ابن باز 92 جم. للاسترشاد، راجع جهة الفتوى.', 'Nisab: 85 g pure gold (karat 24), per IslamWeb. A documented difference: Ibn Baz says 92 g. For guidance only, ask a fatwa authority. (English translation pending qualified review.)');

/// تكوين سطور محتوى البطاقة عند كل تركيبة إظهار/إخفاء (اختبار الوحدة 19.4).
List<String> zakatShareLines(
  ZakatResult result, {
  required bool showWealth,
  required bool showBags,
  required MizanFormat format,
  required DateTime date,
}) {
  final d = '${date.year}/${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}';
  return [
    if (showWealth) tr('إجمالي المال: ${format.egpExact(result.totalWealthEgp)}', 'Total wealth: ${format.egpExact(result.totalWealthEgp)}'),
    if (showBags) ...[
      tr('ذهب خالص: ${format.number(result.gold.pureGrams, decimals: 2)} جم (${format.egpExact(result.gold.valueEgp)})', 'Pure gold: ${format.number(result.gold.pureGrams, decimals: 2)} g (${format.egpExact(result.gold.valueEgp)})'),
      tr('فضة خالصة: ${format.number(result.silver.pureGrams, decimals: 2)} جم (${format.egpExact(result.silver.valueEgp)})', 'Pure silver: ${format.number(result.silver.pureGrams, decimals: 2)} g (${format.egpExact(result.silver.valueEgp)})'),
      tr('نقد: ${format.egpExact(result.cashValueEgp)}', 'Cash: ${format.egpExact(result.cashValueEgp)}'),
    ],
    tr('النصاب: ${format.egpExact(result.nisabValueEgp)}', 'Nisab: ${format.egpExact(result.nisabValueEgp)}'),
    result.hasExcludedWealthNote
        ? tr('الزكاة: $kZakatUnderReview', 'Zakat: $kZakatUnderReview')
        : result.reached
            ? tr('الزكاة المستحقة: ${format.egpExact(result.dueEgp)}', 'Zakat due: ${format.egpExact(result.dueEgp)}')
            : tr('لا زكاة مستحقة — المال دون النصاب', 'No zakat due - wealth is below the nisab'),
    tr('التاريخ: $d', 'Date: $d'),
    kZakatHawlNote,
  ];
}

/// البطاقة كما تُرسم وتُرسل تمامًا (المعاينة مطابقة للمرسوم).
class ZakatShareCard extends StatelessWidget {
  const ZakatShareCard({
    super.key,
    required this.result,
    required this.showWealth,
    required this.showBags,
    required this.format,
    required this.stamp,
    required this.capturedAt,
    this.fxAsOf,
    required this.date,
  });

  final ZakatResult result;
  final bool showWealth;
  final bool showBags;
  final MizanFormat format;
  final SourceStamp stamp;
  final DateTime capturedAt;
  final DateTime? fxAsOf;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final lines = zakatShareLines(result,
        showWealth: showWealth, showBags: showBags, format: format, date: date);
    // بطاقة مشاركة بمقاس ثابت (صورة تُلتقط): نثبّت مقياس الخط داخلها (12.4).
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Container(
      width: 340,
      padding: const EdgeInsets.all(MizanSpacing.x5),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.hairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(tr('زكاتي — ميزان', 'My zakat - Mizan'),
                    style: TextStyle(
                        color: p.text, fontSize: MizanType.s16, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: MizanSpacing.x2),
              const EstimatedTag(),
            ],
          ),
          const SizedBox(height: MizanSpacing.x3),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(line, style: TextStyle(color: p.text, fontSize: MizanType.s14)),
            ),
          const SizedBox(height: MizanSpacing.x3),
          Text(kZakatShareBasisLine,
              style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.6)),
          const SizedBox(height: MizanSpacing.x2),
          StampBadge(stamp: stamp, capturedAt: capturedAt, fxAsOf: fxAsOf),
        ],
      ),
      ),
    );
  }
}

/// التقاط البطاقة PNG من نفس شجرة المعاينة — المرسوم هو المعاين حرفيًّا.
Future<Uint8List> captureCardPng(GlobalKey key) async {
  final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 3);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  return bytes!.buffer.asUint8List();
}

/// المعاينة الإلزامية قبل المشاركة (19.4): لا مشاركة بلا رؤية.
/// مفاتيح الإخفاء: إجمالي المال (افتراضي ظاهر)، تفصيل الباقات (افتراضي مخفي).
Future<void> showZakatShareSheet(
  BuildContext context, {
  required ZakatResult result,
  required SourceStamp stamp,
  required DateTime capturedAt,
  DateTime? fxAsOf,
  DateTime? date,
}) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    useSafeArea: true,
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _ZakatShareSheet(result: result, stamp: stamp, capturedAt: capturedAt, fxAsOf: fxAsOf, date: date),
    ),
  );
}

class _ZakatShareSheet extends ConsumerStatefulWidget {
  const _ZakatShareSheet({required this.result, required this.stamp, required this.capturedAt, this.fxAsOf, this.date});

  final ZakatResult result;
  final SourceStamp stamp;
  final DateTime capturedAt;
  final DateTime? fxAsOf;
  final DateTime? date;

  @override
  ConsumerState<_ZakatShareSheet> createState() => _ZakatShareSheetState();
}

class _ZakatShareSheetState extends ConsumerState<_ZakatShareSheet> {
  final _cardKey = GlobalKey();
  bool _showWealth = true; // افتراضي: إظهار إجمالي المال
  bool _showBags = false; // افتراضي: إخفاء تفصيل الباقات
  bool _sharing = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    return Padding(
      padding: const EdgeInsets.all(MizanSpacing.x5),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('معاينة البطاقة قبل المشاركة', 'Card preview before sharing'),
                style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: MizanSpacing.x3),
            Center(
              child: RepaintBoundary(
                key: _cardKey,
                child: ZakatShareCard(
                  result: widget.result,
                  showWealth: _showWealth,
                  showBags: _showBags,
                  format: format,
                  stamp: widget.stamp,
                  capturedAt: widget.capturedAt,
                  fxAsOf: widget.fxAsOf,
                  date: widget.date ?? mizanNow(),
                ),
              ),
            ),
            const SizedBox(height: MizanSpacing.x3),
            SwitchListTile(
              value: _showWealth,
              onChanged: (v) => setState(() => _showWealth = v),
              title: Text(tr('إظهار إجمالي المال', 'Show total wealth'), style: TextStyle(color: p.text)),
              activeThumbColor: p.gold,
            ),
            SwitchListTile(
              value: _showBags,
              onChanged: (v) => setState(() => _showBags = v),
              title: Text(tr('إظهار تفصيل الباقات', 'Show piece breakdown'), style: TextStyle(color: p.text)),
              activeThumbColor: p.gold,
            ),
            const SizedBox(height: MizanSpacing.x2),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: p.gold, foregroundColor: p.onGold),
                onPressed: _sharing ? null : _share,
                icon: const Icon(Icons.share_outlined, size: 18),
                label: Text(_sharing ? tr('بيترسم…', 'Drawing…') : tr('شارك البطاقة', 'Share the card')),
              ),
            ),
            // أساس الحساب نصًّا حيًّا خارج الصورة المثبّتة (12.4).
            const SizedBox(height: MizanSpacing.x3),
            Text(kZakatShareBasisLine,
                style: TextStyle(color: p.faint, fontSize: MizanType.s12, height: 1.6)),
          ],
        ),
      ),
    );
  }

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      final png = await captureCardPng(_cardKey);
      await SharePlus.instance.share(
        ShareParams(files: [XFile.fromData(png, mimeType: 'image/png', name: 'zakat.png')]),
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }
}
