import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Takes up the room of [child] without showing it.
///
/// In a `Stack` it keeps a place as large as the largest thing that will
/// stand there. The child is not painted, tapped, focused or read aloud, and
/// test finders skip it as they do anything offstage.
class ReservedRoom extends SingleChildRenderObjectWidget {
  /// A child taller than this gets no room at all.
  final double limit;

  ReservedRoom({super.key, this.limit = double.infinity, required Widget child})
    : super(child: ExcludeFocus(child: child));

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderRoom(limit);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderRoom).limit = limit;

  @override
  SingleChildRenderObjectElement createElement() => _RoomElement(this);
}

class _RoomElement extends SingleChildRenderObjectElement {
  _RoomElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {}
}

class _RenderRoom extends RenderProxyBox {
  _RenderRoom(this._limit);

  double _limit;
  set limit(double value) {
    if (_limit == value) return;
    _limit = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    super.performLayout();
    if (size.height > _limit) size = constraints.smallest;
  }

  @override
  void paint(PaintingContext context, Offset offset) {}

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {}
}
