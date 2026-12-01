import 'package:decimal/decimal.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'amount_parse.dart';
import '../../core/ui_lang.dart';
import '../../core/assets/catalog.dart';
import '../../core/assets/world_currencies.dart';
import '../../../l10n/strings_ext.dart';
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

  bool _anyOutdated(PriceBoard b) =>
      [_from, _to].any((c) => c != kConverterEgp && b[c]?.stale == StaleLevel.outdated);

  late AppStrings t;

  String _name(String c) {
    if (c == kConverterEgp) return t.currencyEgp;
    final w = kWorldCurrencyByCode[c];
    if (w != null) return w.label;
    return kAssetByCode[c]?.label ?? c;
  }

  String _flag(String c) => kWorldCurrencyByCode[c]?.flag ?? '';

  Future<String?> _pick(String current) {
    final b = ref.read(freshBoardProvider).asData?.value;
    final p = context.palette;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: p.surface2,
      builder: (_) => CurrencyPickerSheet(
        current: current,
        hasRate: (c) => c == kConverterEgp || b == null || b[c] != null || b.fxToEgp.containsKey(c),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    t = context.t;
    final p = context.palette;
    final format = ref.watch(formatProvider);
    final board = ref.watch(freshBoardProvider);
    final b = board.asData?.value;
    Decimal? rate(String c) => b?[c]?.rawEgp ?? b?.fxToEgp[c];
    final parsed = parseConverterAmount(_controller.text);
    final amount = switch (parsed.kind) {
      AmountParseKind.empty => Decimal.zero,
      AmountParseKind.ok => parsed.value,
      _ => null,
    };
    final out = (amount == null || b == null) ? null : convertAmount(amount, _from, _to, rate);

    Widget picker(String label, String value, ValueChanged<String> onChanged, Key key) => Expanded(
          child: InkWell(
            key: key,
            onTap: () async {
              final v = await _pick(value);
              if (v != null) onChanged(v);
            },
            child: InputDecorator(
              decoration: InputDecoration(labelText: label, suffixIcon: const Icon(Icons.arrow_drop_down)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${_flag(value)} $value'.trim(), maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(_name(value), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: p.muted, fontSize: MizanType.s12)),
                ],
              ),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(t.convTitle)),
      body: ListView(
        padding: const EdgeInsets.all(MizanSpacing.x4),
        children: [
          TextField(
            key: const Key('converter-amount'),
            controller: _controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹.,٫٬]')), LengthLimitingTextInputFormatter(18)],  // l10n-ok: input-formatter character class (accepts Arabic digits/separators as input)
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: t.convAmount,
              helperText: tr('الكسر بنقطة (1.5)، والفاصلة للآلاف فقط (1,500 = ألف وخمسمائة)', 'Decimals with a dot (1.5); a comma only for thousands (1,500 = one thousand five hundred)'),
              helperMaxLines: 2,
              errorText: switch (parsed.kind) {
                AmountParseKind.ambiguous => tr('الفاصلة ملتبسة: اكتب الكسر بنقطة (1.5) من غير فواصل آلاف', 'Ambiguous comma: write decimals with a dot (1.5) and no thousands separators'),
                AmountParseKind.invalid => tr('اكتب رقمًا صحيحًا', 'Enter a valid number'),
                _ => null,
              },
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: MizanSpacing.x3),
          Row(children: [
            picker(t.convFrom, _from, (v) => setState(() => _from = v), const Key('converter-from')),
            IconButton(
              key: const Key('converter-swap'),
              tooltip: t.convSwap,
              icon: Icon(Icons.swap_horiz, color: p.gold),
              onPressed: () => setState(() {
                final t = _from;
                _from = _to;
                _to = t;
              }),
            ),
            picker(t.convTo, _to, (v) => setState(() => _to = v), const Key('converter-to')),
          ]),
          const SizedBox(height: MizanSpacing.x4),
          MizanCard( margin: const EdgeInsets.all(4),
            child: Padding(
              padding: const EdgeInsets.all(MizanSpacing.x4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.convResult, style: TextStyle(color: p.muted, fontSize: MizanType.s14)),
                  const SizedBox(height: MizanSpacing.x2),
                  if (board.isLoading)
                    const SkeletonBox(height: 32)
                  else if (amount == null)
                    Text(t.convEnterNumber, style: TextStyle(color: p.muted))
                  else if (out == null)
                    Text(t.convUnavailable, key: const Key('converter-unavailable'), style: TextStyle(color: p.muted))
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
                    Text(t.convStale,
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
            t.convNote,
            style: TextStyle(color: p.faint, fontSize: MizanType.s12),
          ),
        ],
      ),
    );
  }
}

/// ورقة اختيار العملة: بحث بالرمز أو الاسم (عربي/إنجليزي)، علم ورمز واسم لكل عملة.
class CurrencyPickerSheet extends StatefulWidget {
  const CurrencyPickerSheet({
    super.key,
    required this.current,
    required this.hasRate,
  });
  final String current;
  final bool Function(String code) hasRate;

  @override
  State<CurrencyPickerSheet> createState() => _CurrencyPickerSheetState();
}

class _CurrencyPickerSheetState extends State<CurrencyPickerSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final list = searchWorldCurrencies(_q);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(MizanSpacing.x3),
              child: TextField(
                key: const Key('currency-search'),
                autofocus: false,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: tr('ابحث بالاسم أو الرمز', 'Search by name or code'),
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(
                      child: Text(
                        tr('لا نتائج', 'No results'),
                        key: const Key('currency-empty'),
                        style: TextStyle(color: p.muted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final c = list[i];
                        final ok = widget.hasRate(c.code);
                        return ListTile(
                          key: Key('currency-${c.code}'),
                          dense: true,
                          selected: c.code == widget.current,
                          leading: Text(
                            c.flag,
                            style: const TextStyle(fontSize: 22),
                          ),
                          title: Text(
                            c.label,
                            style: TextStyle(color: ok ? null : p.faint),
                          ),
                          subtitle: ok
                              ? null
                              : Text(
                                  tr('السعر غير متاح الآن', 'Rate unavailable right now'),
                                  style: TextStyle(
                                    color: p.faint,
                                    fontSize: MizanType.s12,
                                  ),
                                ),
                          trailing: Text(
                            c.code,
                            style: TextStyle(
                              color: p.gold,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(c.code),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
