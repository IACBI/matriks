import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A row or column that paints some of its children above the others.
///
/// Entries that change places pass over the ones that stay. Painting them
/// last is all that takes: the order of the widgets, which screen readers
/// and keyboard traversal follow, stays the order of the matrix.
class RaisedFlex extends Flex {
  /// Indices of the children painted last, in child order.
  final Set<int> raised;

  const RaisedFlex({
    super.key,
    required super.direction,
    required this.raised,
    super.children,
  }) : super(mainAxisSize: MainAxisSize.min);

  @override
  RenderFlex createRenderObject(BuildContext context) => _RenderRaisedFlex(
    direction: direction,
    textDirection: getEffectiveTextDirection(context),
    raised: raised,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderFlex renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderRaisedFlex).raised = raised;
  }
}

class _RenderRaisedFlex extends RenderFlex {
  _RenderRaisedFlex({
    required super.direction,
    required super.textDirection,
    required this._raised,
  }) : super(mainAxisSize: MainAxisSize.min);

  Set<int> _raised;
  set raised(Set<int> value) {
    if (setEquals(_raised, value)) return;
    _raised = value;
    markNeedsPaint();
  }

  @override
  void defaultPaint(PaintingContext context, Offset offset) {
    for (final pass in const [false, true]) {
      var index = 0;
      for (var child = firstChild; child != null; child = childAfter(child)) {
        if (_raised.contains(index++) == pass) {
          final parentData = child.parentData! as FlexParentData;
          context.paintChild(child, parentData.offset + offset);
        }
      }
    }
  }
}
