import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/assets/catalog.dart';
import '../../data/pricing_service.dart';
import '../../data/settings.dart';
import '../../pricing/models.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../widgets/mizan_widgets.dart';

/// محوّل العملات: الجنيه والعملات الست من نفس أسعار الصرف المرجعية المعروضة في تبويب الأسعار.
/// لا سعر خارجي ولا سعر مخترع: التحويل بين عملتين يمر بالجنيه (مبلغ × جنيه/وحدة المصدر ÷ جنيه/وحدة الهدف).
/// السعر مرجعي وليس سعر شراء أو بيع الصرافة أو البنك.
const kConverterEgp = 'EGP';

/// يحسب التحويل؛ null لو سعر أي طرف غير متاح أو الهدف صفر. دالة نقية للاختبار.
Decimal? convertAmount(Decimal amount, String from, String to, Decimal? Function(String code) egpPerUnit) {
  if (amount < Decimal.zero) return null; // لا مبالغ سالبة
  if (from == to) return amount;
  final f = from == kConverterEgp ? Decimal.one : egpPerUnit(from);
  final t = to == kConverterEgp ? Decimal.one : egpPerUnit(to);
  if (f == null || t == null || t == Decimal.zero) return null;
  final r = (amount * f / t);
  return r.toDecimal(scaleOnInfinitePrecision: 8);
}

class ConverterScreen extends ConsumerStatefulWidget {
  const ConverterScreen({super.key});

  @override
  ConsumerState<ConverterScreen> createState() => _ConverterScreenState();
}

class _ConverterScreenState extends ConsumerState<ConverterScreen> {
  final _controller = TextEditingController(text: '100');
  String _from = 'USD';
  String _to = kConverterEgp;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  static final _codes = [kConverterEgp, for (final a in kAssets) if (a.kind == AssetKind.currency) a.code];

  bool _anyOutdated(PriceBoard b) =>
      [_from, _to].any((c) => c != kConverterEgp && b[c]?.stale == StaleLevel.outdated);

  String _name(String c) => c == kConverterEgp ? 'جنيه مصري' : kAssets.firstWhere((a) => a.code == c).nameAr;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final format = ref.watch(formatProvider);
    final board = ref.watch(freshBoardProvider);
    final b = board.asData?.value;
    Decimal? rate(String c) => b?[c]?.rawEgp;
    final raw = _controller.text.trim().replaceAll(',', '');
    final amount = Decimal.tryParse(raw.isEmpty ? '0' : raw);
    final out = (amount == null || b == null) ? null : convertAmount(amount, _from, _to, rate);

    Widget picker(String label, String value, ValueChanged<String> onChanged) => Expanded(
          child: InputDecorator(
            decoration: InputDecoration(labelText: label),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: value,
                isExpanded: true,
                dropdownColor: p.surface2,
                items: [for (final c in _codes) DropdownMenuItem(value: c, child: Text('${_name(c)} ($c)'))],
                onChanged: (v) => v == null ? null : onChanged(v),
              ),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('محوّل العملات')),
      body: ListView(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        children: [
          TextField(
            key: const Key('converter-amount'),
            controller: _controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(18)],
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(labelText: 'المبلغ'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: MizanSpacing.x3),
          Row(children: [
            picker('من', _from, (v) => setState(() => _from = v)),
            IconButton(
              key: const Key('converter-swap'),
              tooltip: 'اعكس العملتين',
              icon: Icon(Icons.swap_horiz, color: p.gold),
              onPressed: () => setState(() {
                final t = _from;
                _from = _to;
                _to = t;
              }),
            ),
            picker('إلى', _to, (v) => setState(() => _to = v)),
          ]),
          const SizedBox(height: MizanSpacing.x4),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('النتيجة', style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                  const SizedBox(height: MizanSpacing.x2),
                  if (board.isLoading)
                    const SkeletonBox(height: 32)
                  else if (amount == null)
                    Text('اكتب رقم صحيح', style: TextStyle(color: p.muted))
                  else if (out == null)
                    Text('سعر العملة مش متاح دلوقتي', key: const Key('converter-unavailable'), style: TextStyle(color: p.muted))
                  else
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        '${format.number(out, decimals: 2)} $_to',
                        key: const Key('converter-result'),
                        style: TextStyle(color: p.gold, fontSize: MizanType.s28, fontWeight: FontWeight.w600),
                      ),
                    ),
                  if (b != null && _anyOutdated(b)) ...[
                    const SizedBox(height: MizanSpacing.x2),
                    Text('سعر الصرف قديم، النتيجة تقريبية وممكن تكون اختلفت.',
                        key: const Key('converter-stale'), style: TextStyle(color: p.warn, fontSize: MizanType.s12)),
                  ],
                  if (b != null) ...[
                    const SizedBox(height: MizanSpacing.x3),
                    StampBadge(stamp: b.stamp, capturedAt: b.capturedAt, fxAsOf: b.fxAsOf),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: MizanSpacing.x3),
          Text(
            'التحويل بسعر الصرف المرجعي المعروض في تبويب الأسعار، مش سعر شراء أو بيع الصرافة أو البنك. السعر الفعلي عند التنفيذ بيختلف.',
            style: TextStyle(color: p.faint, fontSize: MizanType.s12),
          ),
        ],
      ),
    );
  }
}
