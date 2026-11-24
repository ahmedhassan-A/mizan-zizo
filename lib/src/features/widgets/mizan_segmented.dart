import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// تحكم مقسّم بقرص منزلق (Segmented pill): القرص الذهبي ينزلق بين الخيارات.
/// الحركة بـ MizanMotion.fast وتتوقف تماماً (Duration.zero) لو النظام يعطّل الحركة.
/// يدعم RTL (الخيار الأول من جهة البداية) وتكبير الخط (الارتفاع ينمو بالنص) وSemantics (زر + selected).
class MizanSegmented<T> extends StatelessWidget {
  const MizanSegmented({
    super.key,
    required this.options,
    required this.labels,
    required this.selected,
    required this.onChanged,
  }) : assert(options.length == labels.length && options.length >= 2);

  final List<T> options;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final n = options.length;
    final idx = options.indexOf(selected).clamp(0, n - 1);
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final dur = reduce ? Duration.zero : MizanMotion.fast;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final h = (scale > 1 ? 40 + (scale - 1) * 6 : 40.0).clamp(40.0, 56.0).toDouble();
    return Container(
      key: const Key('mizan-segmented'),
      height: h,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(MizanRadii.pill),
        border: Border.all(color: p.hairline),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: dur,
            curve: MizanMotion.ease,
            alignment: AlignmentDirectional(n == 1 ? 0 : -1 + 2 * idx / (n - 1), 0),
            child: FractionallySizedBox(
              widthFactor: 1 / n,
              heightFactor: 1,
              child: DecoratedBox(
                key: const Key('mizan-segmented-pill'),
                decoration: BoxDecoration(color: p.gold, borderRadius: BorderRadius.circular(MizanRadii.pill)),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == idx,
                    label: labels[i],
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(MizanRadii.pill),
                      onTap: () => onChanged(options[i]),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: AnimatedDefaultTextStyle(
                              duration: dur,
                              style: (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(
                                color: i == idx ? p.onGold : p.text,
                                fontWeight: i == idx ? FontWeight.w700 : FontWeight.w500,
                              ),
                              child: Text(labels[i]),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          ),
        ],
      ),
    );
  }
}
