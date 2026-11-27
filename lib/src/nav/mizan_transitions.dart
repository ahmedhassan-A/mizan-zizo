import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// انتقال الصفحات المدفوعة: تلاشٍ مع صعود خفيف (٤٪ من الارتفاع) وانزلاق للصفحة السابقة
/// بعمق بسيط. ٣٢٠ مللي بمنحنى هادئ. يتعطل تحت «إزالة الحركة».
Page<void> mizanPage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    name: state.name ?? state.path,
    child: child,
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    transitionsBuilder: (context, animation, secondary, child) {
      if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return child;
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      final back = CurvedAnimation(
        parent: secondary,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: Tween<double>(begin: 1, end: 0.9).animate(back),
        child: SlideTransition(
          position: Tween<Offset>(
            begin: Offset.zero,
            end: const Offset(0, -0.012),
          ).animate(back),
          child: FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.04),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          ),
        ),
      );
    },
  );
}

/// تبديل التبويبات: كل التبويبات تبقى حية (مثل IndexedStack فتحفظ التمرير والحالة)،
/// والتبويب الجديد يدخل بتلاشٍ وانزلاق أفقي قصير في اتجاه التنقل، والقديم يتلاشى.
class MizanTabSwitcher extends StatefulWidget {
  const MizanTabSwitcher({
    super.key,
    required this.index,
    required this.children,
  });

  final int index;
  final List<Widget> children;

  @override
  State<MizanTabSwitcher> createState() => _MizanTabSwitcherState();
}

class _MizanTabSwitcherState extends State<MizanTabSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
    value: 1,
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
  );
  late int _prev = widget.index;
  int _dir = 1;

  @override
  void didUpdateWidget(MizanTabSwitcher old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _prev = old.index;
      // الاتجاه الفعلي على الشاشة: في RTL يمين = رقم أصغر.
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final forward = widget.index > old.index;
      _dir = (forward != rtl) ? 1 : -1;
      if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) {
        _c.value = 1;
      } else {
        _c.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final t = _t.value;
        final animating = t < 1;
        return Stack(
          fit: StackFit.expand,
          children: [
            for (var i = 0; i < widget.children.length; i++)
              _slot(i, t, animating),
          ],
        );
      },
    );
  }

  Widget _slot(int i, double t, bool animating) {
    final cur = i == widget.index;
    final out = animating && i == _prev && !cur;
    final visible = cur || out;
    Widget w = widget.children[i];
    if (cur && animating) {
      w = Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(_dir * 28 * (1 - t), 0),
          child: w,
        ),
      );
    } else if (out) {
      w = IgnorePointer(
        child: Opacity(
          opacity: (1 - t * 1.4).clamp(0, 1),
          child: Transform.translate(
            offset: Offset(-_dir * 16 * t, 0),
            child: w,
          ),
        ),
      );
    }
    return Offstage(
      offstage: !visible,
      // التبويبات المخفية لا تُبلّغ شريط التطبيق بتمريرها (يلوّن الشريط كأن الصفحة الحالية ممرَّرة تحته).
      child: NotificationListener<ScrollNotification>(
        onNotification: (_) => !cur,
        child: TickerMode(enabled: visible, child: w),
      ),
    );
  }
}
