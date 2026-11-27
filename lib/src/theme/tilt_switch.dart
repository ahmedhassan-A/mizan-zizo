import 'package:material_ui/material_ui.dart';

import '../../l10n/strings_ext.dart';
import 'app_theme.dart';
import 'tilt.dart';
import 'tokens.dart';

/// مفتاح تشغيل/إيقاف ميل المجسّمات مع الجهاز (افتراضيًا مفعّل).
class TiltSwitchTile extends StatefulWidget {
  const TiltSwitchTile({super.key});

  @override
  State<TiltSwitchTile> createState() => _TiltSwitchTileState();
}

class _TiltSwitchTileState extends State<TiltSwitchTile> {
  @override
  void initState() {
    super.initState();
    MizanTilt.instance.load();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return ValueListenableBuilder<bool>(
      valueListenable: MizanTilt.instance.enabled,
      builder: (context, on, _) => SwitchListTile(
        title: Text(context.t.tilt3d, style: TextStyle(color: p.text)),
        subtitle: Text(context.t.tilt3dSub,
            style: TextStyle(color: p.faint, fontSize: MizanType.s12)),
        value: on,
        onChanged: (v) => MizanTilt.instance.setEnabled(v),
      ),
    );
  }
}
