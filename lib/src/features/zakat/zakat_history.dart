import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/portfolio_providers.dart';
import '../../engines/zakat_engine.dart';
import '../../data/zakat_record.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'zakat_pdf.dart';
import 'zakat_pdf_sheet.dart';
import '../widgets/mizan_widgets.dart';

Future<void> showZakatHistory(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ZakatHistorySheet(),
    );

String _day(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

class ZakatHistorySheet extends ConsumerWidget {
  const ZakatHistorySheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final records = ref.watch(zakatRecordsProvider);
    return Padding(
      padding: const EdgeInsets.all(MizanSpacing.x5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('سجل الزكاة', style: TextStyle(color: p.text, fontSize: 18, fontWeight: FontWeight.w600)),
          const SizedBox(height: MizanSpacing.x2),
          Text('كل سجل لقطة ثابتة بالأرقام وقت الحفظ، مش بيتحسب من جديد.',
              style: TextStyle(color: p.muted, fontSize: 12)),
          const SizedBox(height: MizanSpacing.x3),
          records.when(
            loading: () => const SkeletonBox(height: 96),
            error: (_, _) => Text('السجل ماتفتحش.', style: TextStyle(color: p.warn)),
            data: (list) => list.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('لسه مفيش سجلات محفوظة.', style: TextStyle(color: p.muted)))
                : Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [for (final r in list) _Row(rec: r)],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _Row extends ConsumerWidget {
  const _Row({required this.rec});
  final ZakatRecord rec;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    return ListTile(
      title: Text(_day(rec.savedAt.toLocal()), style: TextStyle(color: p.text)),
      subtitle: Text(
          [
            rec.dueText == kZakatUnderReview
                ? rec.dueText
                : (rec.reached ? 'الزكاة المستحقة: ${rec.dueText}' : 'دون النصاب'),
            if ((ZakatReportData.methodVersionOf(rec.reportJson) ?? ZakatEngine.methodVersion) < ZakatEngine.methodVersion)
              'حُسب بطريقة سابقة',
          ].join(' · '),
          style: TextStyle(color: p.muted)),
      trailing: IconButton(
        tooltip: 'احذف السجل',
        icon: const Icon(Icons.delete_outline),
        onPressed: () async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('تحذف السجل؟'),
              content: const Text('السجل هيتمسح من جهازك ومش هينفع ترجعه.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لأ')),
                TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('احذف')),
              ],
            ),
          );
          if (ok == true) {
            try {
              await ref.read(zakatRecordsProvider.notifier).remove(rec.id);
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('مقدرناش نمسح السجل، وهو لسه موجود. حاول تاني.')));
              }
            }
          }
        },
      ),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => SavedRecordView(rec: rec),
      ),
    );
  }
}

/// عرض سجل محفوظ وتصدير PDF منه: من نص السجل المحفوظ نفسه، بلا إعادة حساب.
class SavedRecordView extends StatefulWidget {
  const SavedRecordView({super.key, required this.rec});
  final ZakatRecord rec;

  @override
  State<SavedRecordView> createState() => _SavedRecordViewState();
}

class _SavedRecordViewState extends State<SavedRecordView> {
  String? _error;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    ZakatReportData? data;
    try {
      data = ZakatReportData.decode(widget.rec.reportJson);
    } on FormatException {
      data = null;
    }
    return Padding(
      padding: const EdgeInsets.all(MizanSpacing.x5),
      child: SingleChildScrollView(
        child: data == null
            ? Text('السجل ده تالف ومش هينفع يتعرض.', style: TextStyle(color: p.warn))
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (data.methodVersion < ZakatEngine.methodVersion)
                    Padding(
                      padding: const EdgeInsets.only(bottom: MizanSpacing.x3),
                      child: Text(kZakatEarlierMethod, style: TextStyle(color: p.warn)),
                    ),
                  ZakatPaperPreview(data: data),
                  if (_error != null) Text(_error!, style: TextStyle(color: p.warn)),
                  const SizedBox(height: MizanSpacing.x3),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : () => _export(data!),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: Text(_busy ? 'بيتولّد…' : 'احفظ أو شارك PDF'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Future<void> _export(ZakatReportData data) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await buildZakatPdf(data);
      await SharePlus.instance.share(
        ShareParams(files: [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'zakat-record.pdf')]),
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'التقرير ماتولدش. جرّب تاني.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
