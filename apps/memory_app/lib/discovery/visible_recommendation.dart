import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Observes the painted viewport rather than treating a lazily built, cached
/// list item as seen. Explore rows can be clipped by two different viewports.
class VisibleRecommendation extends StatefulWidget {
  const VisibleRecommendation({
    super.key,
    required this.active,
    required this.onVisible,
    required this.child,
  });

  final bool active;
  final VoidCallback onVisible;
  final Widget child;

  @override
  State<VisibleRecommendation> createState() => _VisibleRecommendationState();
}

class _VisibleRecommendationState extends State<VisibleRecommendation>
    with WidgetsBindingObserver {
  Set<ScrollPosition> _positions = {};
  bool _currentRoute = false;
  bool _scheduled = false;
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _currentRoute = ModalRoute.isCurrentOf(context) ?? true;
    final positions = <ScrollPosition>{
      for (final axis in Axis.values)
        ?Scrollable.maybeOf(context, axis: axis)?.position,
    };
    for (final position in _positions.difference(positions)) {
      position.removeListener(_schedule);
    }
    for (final position in positions.difference(_positions)) {
      position.addListener(_schedule);
    }
    _positions = positions;
    _schedule();
  }

  @override
  void didUpdateWidget(covariant VisibleRecommendation oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _schedule();
  }

  @override
  void didChangeMetrics() => _schedule();

  void _schedule() {
    if (_reported || _scheduled || !widget.active || !_currentRoute) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !widget.active || !_currentRoute) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) return;
      Rect bounds(RenderBox box) =>
          MatrixUtils.transformRect(box.getTransformTo(null), box.paintBounds);
      final card = bounds(box);
      var clipped = card;
      for (
        var ancestor = box.parent;
        ancestor != null;
        ancestor = ancestor.parent
      ) {
        if (ancestor is RenderBox && ancestor is RenderAbstractViewport) {
          clipped = clipped.intersect(bounds(ancestor));
        }
      }
      if (clipped.isEmpty ||
          clipped.width * clipped.height < card.width * card.height * .5) {
        return;
      }
      _reported = true;
      widget.onVisible();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final position in _positions) {
      position.removeListener(_schedule);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
