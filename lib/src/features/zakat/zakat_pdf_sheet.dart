import 'package:mizan/src/core/clock.dart';
import '../../core/ui_lang.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/portfolio_providers.dart';
import '../../data/settings.dart';
import '../../data/zakat_record.dart';
import '../../data/auth_state.dart';
import '../../engines/zakat_engine.dart';
import '../../pricing/models.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'zakat_pdf.dart';

/// قيمة «الزكاة المستحقة» كما ظهرت للمستخدم: بنيوية من النتيجة عبر buildZakatReportData
/// (لا مطابقة نص مترجم — مطابقة البادئة العربية وحدها كانت ترمي StateError في الوضع الإنجليزي
/// فلا يُحفظ السجل). reportJson لا يتغير: الحقل لا يُسلسل.
String zakatDueRowValue(ZakatReportData data) {
  if (data.dueValue.isEmpty) throw StateError('due-value-missing'); // diagnostic only: sheet data always comes from buildZakatReportData
  return data.dueValue;
}

/// المعاينة الإلزامية قبل الحفظ/المشاركة (19.8): الورقة بيضاء دائمًا (ورق)،
/// وتُرسم من نفس بيانات التقرير التي يُولَّد منها الـPDF.
Future<void> showZakatPdfSheet(
  BuildContext context, {
  required ZakatInputs inputs,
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
    builder: (ctx) => _ZakatPdfSheet(
        inputs: inputs, result: result, stamp: stamp, capturedAt: capturedAt, fxAsOf: fxAsOf, date: date),
  );
}

class ZakatPaperPreview extends StatelessWidget {
  const ZakatPaperPreview({super.key, required this.data});

  final ZakatReportData data;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF212121);
    const faint = Color(0xFF616161);
    return Container(
      padding: const EdgeInsets.all(MizanSpacing.x4),
      color: const Color(0xFFFFFFFF),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: ink, fontSize: 12, height: 1.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                    child: Text(data.title,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(border: Border.all(color: faint)),
                  child: Text(data.estimatedStamp, style: const TextStyle(color: faint)),
                ),
              ],
            ),
            Text(data.dateLine, style: const TextStyle(color: faint)),
            const Divider(),
            for (final s in data.sections) ...[
              Text(s.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              for (final r in s.rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: LayoutBuilder(
                    builder: (context, box) => Row(
                      children: [
                        Expanded(child: Text(r.label)),
                        // القيم الطويلة («قيد المراجعة» الإنجليزية مثلًا) كانت تفيض يمينًا؛ تُقيَّد
                        // بنصف العرض فتلتف، والقصيرة منها تبقى بحجمها الذاتي في مكانها بلا تغيير.
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: (box.maxWidth * 0.55).roundToDouble()),
                          child: Text(r.value, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ],
                    ),
                  ),
                ),
              const Divider(),
            ],
            Text(tr('الأساس الشرعي', 'Religious basis'), style: TextStyle(fontWeight: FontWeight.w600)),
            Text(data.basis),
            const SizedBox(height: 6),
            Text(data.priceLine, style: const TextStyle(color: faint)),
            const Divider(),
            Text(data.disclaimer, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _ZakatPdfSheet extends ConsumerStatefulWidget {
  const _ZakatPdfSheet(
      {required this.inputs, required this.result, required this.stamp, required this.capturedAt, this.fxAsOf, this.date});

  final ZakatInputs inputs;
  final ZakatResult result;
  final SourceStamp stamp;
  final DateTime capturedAt;
  final DateTime? fxAsOf;
  final DateTime? date;

  @override
  ConsumerState<_ZakatPdfSheet> createState() => _ZakatPdfSheetState();
}

class _ZakatPdfSheetState extends ConsumerState<_ZakatPdfSheet> {
  bool _busy = false;
  bool _saved = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    final data = buildZakatReportData(
      inputs: widget.inputs,
      result: widget.result,
      format: format,
      stamp: widget.stamp,
      capturedAt: widget.capturedAt,
      fxAsOf: widget.fxAsOf,
      date: widget.date ?? mizanNow(),
    );
    return Padding(
      padding: const EdgeInsets.all(MizanSpacing.x5),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr('معاينة التقرير قبل الحفظ', 'Report preview before saving'),
                style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: MizanSpacing.x3),
            ZakatPaperPreview(data: data),
            const SizedBox(height: MizanSpacing.x3),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: MizanSpacing.x2),
                child: Text(_error!, style: TextStyle(color: p.warn)),
              ),
            if (ref.watch(isSignedInForRecords))
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _saved ? null : () => _save(data),
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  label: Text(_saved ? tr('اتحفظ في سجل الزكاة', 'Saved to the zakat record') : tr('احفظ في سجل الزكاة', 'Save to the zakat record')),
                ),
              ),
            if (ref.watch(isSignedInForRecords))
              Padding(
                padding: EdgeInsets.symmetric(vertical: MizanSpacing.x2),
                child: Text(tr('السجل بيتحفظ على جهازك بالأرقام اللي ظهرت دلوقتي، ومش بيتغير لو الأسعار اتغيرت.', 'The record is saved on your device with the numbers shown now and does not change if prices change.'),
                    style: TextStyle(fontSize: 12)),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: p.gold, foregroundColor: p.onGold),
                onPressed: _busy ? null : () => _export(data),
                icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                label: Text(_busy ? tr('بيتولّد…', 'Generating…') : (_error == null ? tr('احفظ أو شارك PDF', 'Save or share PDF') : tr('حاول تاني', 'Try again'))),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save(ZakatReportData data) async {
    try {
      final now = DateTime.now();
      await ref.read(zakatRecordsProvider.notifier).save(ZakatRecord(
            id: 'zr_${now.microsecondsSinceEpoch}',
            savedAt: now,
            dueText: zakatDueRowValue(data),
            reached: widget.result.reached,
            reportJson: data.encode(),
          ));
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      if (mounted) setState(() => _error = tr('السجل ماتحفظش. جرّب تاني.', 'The record wasn\'t saved. Try again.'));
    }
  }

  Future<void> _export(ZakatReportData data) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await buildZakatPdf(data);
      await SharePlus.instance.share(
        ShareParams(files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'zakat-report.pdf')]),
      );
    } catch (_) {
      if (mounted) setState(() => _error = tr('التقرير ماتولدش. جرّب تاني.', 'The report wasn\'t generated. Try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
