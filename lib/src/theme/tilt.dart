import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مصدر قراءات التسارع (قابل للاستبدال في الاختبارات).
typedef TiltSource = Stream<List<double>> Function();

Stream<List<double>> _defaultSource() => accelerometerEventStream(
      samplingPeriod: SensorInterval.uiInterval,
    ).map((e) => [e.x, e.y, e.z]);

/// خدمة ميل الجهاز: اشتراك واحد مشترك في الحساس، يعمل فقط وقت وجود مجسّم ظاهر على الشاشة.
/// القيمة [offset] بين -1 و1 على المحورين، نسبةً لوضع الإمساك المعتاد (خط أساس بطيء التكيّف).
class MizanTilt {
  MizanTilt._();
  static final MizanTilt instance = MizanTilt._();

  static const _kPref = 'settings.tilt3d';

  /// مفتاح التشغيل/الإيقاف من الإعدادات (افتراضيًا مفعّل).
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(true);
  final ValueNotifier<Offset> offset = ValueNotifier<Offset>(Offset.zero);

  TiltSource source = _defaultSource;

  /// الاختبارات تغلق الحساس الحقيقي افتراضيًا (لا قناة منصة هناك)؛ تفتحه عبر [source].
  @visibleForTesting
  static bool hardwareEnabled = true;

  /// ما يعادل ±1: فرق التسارع (م/ث²) عن خط الأساس.
  static const double fullScale = 4.0;
  static const double _fast = 0.25;
  static const double _slow = 0.01;
  /// عتبة النشر: رعشة اليد وحدها (أقل من هذا) لا تعيد رسم شيء.
  static const double _minStep = 0.07;
  static const double _deadZone = 0.06;
  static const Duration _minGap = Duration(milliseconds: 80);

  /// أثناء التمرير لا نعيد رسم المجسمات (يبقى آخر وضع) فلا تنافس التمرير على الإطارات.
  bool scrolling = false;

  @visibleForTesting
  DateTime Function() clock = DateTime.now;
  DateTime _lastPublish = DateTime.fromMillisecondsSinceEpoch(0);
  int _users = 0;
  StreamSubscription<List<double>>? _sub;
  double _bx = 0, _by = 0, _fx = 0, _fy = 0;
  bool _seeded = false;
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      enabled.value = p.getBool(_kPref) ?? true;
    } catch (_) {}
  }

  Future<void> setEnabled(bool v) async {
    enabled.value = v;
    if (!v) offset.value = Offset.zero;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_kPref, v);
    } catch (_) {}
  }

  /// مجسّم ظاهر يطلب القراءات؛ يُفتح الحساس عند أول مستخدم.
  void attach() {
    _users++;
    if (_users == 1) _start();
  }

  void detach() {
    if (_users > 0) _users--;
    if (_users == 0) _stop();
  }

  /// إيقاف مؤقت عند خروج التطبيق للخلفية، واستئناف إن بقي مستخدمون.
  void setForeground(bool fg) {
    if (!fg) {
      _stop();
    } else if (_users > 0) {
      _start();
    }
  }

  void _start() {
    if (_sub != null) return;
    if (!hardwareEnabled && identical(source, _defaultSource)) return;
    try {
      _sub = source().listen(feed, onError: (_) {}, cancelOnError: false);
    } catch (_) {
      _sub = null;
    }
  }

  void _stop() {
    _sub?.cancel();
    _sub = null;
    _seeded = false;
    if (offset.value != Offset.zero) offset.value = Offset.zero;
  }

  /// معالجة قراءة واحدة (عامة للاختبار): مرشّح تمرير منخفض ثم طرح خط الأساس البطيء.
  @visibleForTesting
  void feed(List<double> v) {
    if (v.length < 2 || !v[0].isFinite || !v[1].isFinite) return;
    if (!_seeded) {
      _bx = _fx = v[0];
      _by = _fy = v[1];
      _seeded = true;
    }
    _fx += (v[0] - _fx) * _fast;
    _fy += (v[1] - _fy) * _fast;
    _bx += (_fx - _bx) * _slow;
    _by += (_fy - _by) * _slow;
    double q(double v) {
      final c = (v / fullScale).clamp(-1.0, 1.0);
      if (c.abs() < _deadZone) return 0.0;
      return (c * 12).roundToDouble() / 12; // درجات منفصلة: أقل تغيّرات ممكنة
    }
    final next = Offset(q(_fx - _bx), q(_fy - _by));
    if (scrolling) return;
    if ((next - offset.value).distance < _minStep) return;
    final now = clock();
    if (now.difference(_lastPublish) < _minGap) return;
    _lastPublish = now;
    offset.value = next;
  }

  @visibleForTesting
  bool get listening => _sub != null;

  @visibleForTesting
  void resetForTest() {
    _stop();
    _users = 0;
    _seeded = false;
    source = _defaultSource;
    scrolling = false;
    clock = DateTime.now;
    _lastPublish = DateTime.fromMillisecondsSinceEpoch(0);
    enabled.value = true;
  }
}

/// يلفّ صورة مجسّمة: ميل منظوري خفيف ولمعة ذهبية تنزلق مع ميل الجهاز.
/// بلا حركة (يرجع الابن كما هو) عند: تقليل الحركة من النظام، تكبير الخط فوق ×1.3،
/// شاشة غير ظاهرة، إيقاف الإعداد، أو غياب الحساس. النص لا يدخل هنا أبدًا.
class MizanTiltLayer extends StatefulWidget {
  const MizanTiltLayer({super.key, required this.child, this.maxAngle = 0.18, this.previewOffset});

  final Widget child;

  /// للاختبارات المرئية فقط: يعرض الأثر بميل ثابت دون حساس.
  @visibleForTesting
  final Offset? previewOffset;
  final double maxAngle;

  @override
  State<MizanTiltLayer> createState() => _MizanTiltLayerState();
}

class _MizanTiltLayerState extends State<MizanTiltLayer> with WidgetsBindingObserver {
  bool _attached = false;

  bool _shouldRun(BuildContext context) {
    final mq = MediaQuery.maybeOf(context);
    if (mq == null) return false;
    if (mq.disableAnimations) return false;
    if (mq.textScaler.scale(14) / 14 > 1.3) return false;
    if (!TickerMode.valuesOf(context).enabled) return false;
    return MizanTilt.instance.enabled.value;
  }

  void _sync() {
    final run = _shouldRun(context);
    if (run && !_attached) {
      _attached = true;
      MizanTilt.instance.attach();
    } else if (!run && _attached) {
      _attached = false;
      MizanTilt.instance.detach();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MizanTilt.instance.enabled.addListener(_onEnabled);
    MizanTilt.instance.load();
  }

  void _onEnabled() {
    if (mounted) setState(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    MizanTilt.instance.setForeground(state == AppLifecycleState.resumed);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MizanTilt.instance.enabled.removeListener(_onEnabled);
    if (_attached) MizanTilt.instance.detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fixed = widget.previewOffset;
    if (fixed == null && !_attached) return widget.child;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ValueListenableBuilder<Offset>(
      valueListenable: MizanTilt.instance.offset,
      child: widget.child,
      builder: (context, live, child) {
        final o = fixed ?? live;
        if (o == Offset.zero) return child!;
        final dx = rtl ? -o.dx : o.dx;
        final m = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateX(-o.dy * widget.maxAngle)
          ..rotateY(dx * widget.maxAngle);
        final shift = (dx * 1.2).clamp(-1.2, 1.2);
        return RepaintBoundary(
          key: const ValueKey('mizan-tilt-fx'),
          child: Transform(
            alignment: Alignment.center,
            transform: m,
            child: ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment(-1.0 + shift, -1.0),
                end: Alignment(0.2 + shift, 1.0),
                colors: const [Color(0x00FFF1C2), Color(0x00FFF1C2), Color(0x4DFFF1C2), Color(0x00FFF1C2), Color(0x00FFF1C2)],
                stops: const [0.0, 0.34, 0.5, 0.66, 1.0],
              ).createShader(r),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
