import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Fits a card's content to a fixed height: it grows while there is room when
/// [grow] is set, shrinks slightly when there is not, and only then scrolls.
/// Without a height limit the content keeps its natural size.
class FittedBody extends StatelessWidget {
  const FittedBody({super.key, this.grow = false, required this.child});

  final bool grow;
  final Widget child;

  @override
  Widget build(BuildContext context) => _ScaleToFit(
    scales: grow ? _grow : _shrink,
    child: SingleChildScrollView(primary: false, child: child),
  );

  static const _shrink = [1.0, .95, .9, .85, .8];
  static const _grow = [1.5, 1.4, 1.3, 1.2, 1.1, ..._shrink];
}

class _ScaleToFit extends SingleChildRenderObjectWidget {
  const _ScaleToFit({required this.scales, super.child});

  /// Tried in order, largest first.
  final List<double> scales;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScaleToFit(scales);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderScaleToFit renderObject,
  ) => renderObject.scales = scales;
}

class _RenderScaleToFit extends RenderProxyBox {
  _RenderScaleToFit(this._scales);

  List<double> _scales;
  set scales(List<double> value) {
    if (identical(value, _scales)) return;
    _scales = value;
    markNeedsLayout();
  }

  double _scale = 1;

  @override
  void performLayout() {
    final child = this.child!;
    final width = constraints.maxWidth, height = constraints.maxHeight;
    if (!height.isFinite) {
      _scale = 1;
      child.layout(constraints, parentUsesSize: true);
      size = child.size;
      return;
    }
    for (final scale in _scales) {
      _scale = scale;
      child.layout(
        BoxConstraints(
          minWidth: width / scale,
          maxWidth: width / scale,
          maxHeight: height / scale,
        ),
        parentUsesSize: true,
      );
      // The scroll view is shorter than its limit only when all of it shows.
      if (child.size.height < height / scale - .5) break;
    }
    size = constraints.biggest;
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_scale == 1) {
      layer = null;
      super.paint(context, offset);
    } else {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform,
        super.paint,
        oldLayer: layer as TransformLayer?,
      );
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      result.addWithPaintTransform(
        transform: _transform,
        position: position,
        hitTest: (result, position) =>
            super.hitTestChildren(result, position: position),
      );

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) =>
      transform.multiply(_transform);
}
