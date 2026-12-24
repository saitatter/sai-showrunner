import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'layout.dart';

/// Lays out Home widgets on the column grid and, given a [motion], slides them
/// to their new places when the arrangement changes.
class DashboardBoard extends MultiChildRenderObjectWidget {
  const DashboardBoard({
    super.key,
    required this.spacing,
    required this.motion,
    required List<DashboardBoardTile> super.children,
  });

  final double spacing;

  /// Null moves widgets at once.
  final AnimationController? motion;

  @override
  RenderDashboardBoard createRenderObject(BuildContext context) =>
      RenderDashboardBoard(spacing: spacing, motion: motion);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderDashboardBoard renderObject,
  ) => renderObject
    ..spacing = spacing
    ..motion = motion;
}

class DashboardBoardTile extends ParentDataWidget<DashboardTileData> {
  const DashboardBoardTile({
    super.key,
    required this.column,
    required this.span,
    this.height,
    required super.child,
  });

  final int column;
  final int span;

  /// Null fits the content.
  final double? height;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as DashboardTileData;
    if (data.column == column && data.span == span && data.height == height) {
      return;
    }
    data
      ..column = column
      ..span = span
      ..height = height;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => DashboardBoard;
}

final class DashboardTileData extends ContainerBoxParentData<RenderBox> {
  int column = 0, span = dashboardColumns;
  double? height;

  /// Where the tile was when it last had to move; [offset] is where it goes.
  Offset? from;
}

class RenderDashboardBoard extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, DashboardTileData>,
        RenderBoxContainerDefaultsMixin<RenderBox, DashboardTileData> {
  RenderDashboardBoard({required this._spacing, required this._motion});

  double _spacing;
  set spacing(double value) {
    if (value == _spacing) return;
    _spacing = value;
    markNeedsLayout();
  }

  AnimationController? _motion;
  set motion(AnimationController? value) {
    if (value == _motion) return;
    if (attached) {
      _motion?.removeListener(markNeedsPaint);
      value?.addListener(markNeedsPaint);
    }
    _motion = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _motion?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _motion?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! DashboardTileData) {
      child.parentData = DashboardTileData();
    }
  }

  /// The distance from one column to the next.
  double get columnStep => (size.width + _spacing) / dashboardColumns;

  /// Final places of the tiles in order, without any motion in progress.
  List<Rect> get tileRects => [
    for (final child in getChildrenAsList()) _data(child).offset & child.size,
  ];

  static DashboardTileData _data(RenderBox child) =>
      child.parentData! as DashboardTileData;

  /// Set from the layout that moves tiles until [_motion] may start.
  bool _starting = false;

  Offset _visibleOffset(DashboardTileData data) {
    final from = data.from, motion = _motion;
    if (from == null || motion == null) return data.offset;
    if (_starting) return from;
    if (!motion.isAnimating) return data.offset;
    return Offset.lerp(
      from,
      data.offset,
      Curves.easeOutCubic.transform(motion.value),
    )!;
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final step = (width + _spacing) / dashboardColumns;
    final children = getChildrenAsList();
    for (final child in children) {
      final data = _data(child);
      child.layout(
        BoxConstraints.tightFor(
          width: data.span * step - _spacing,
          height: data.height,
        ),
        parentUsesSize: true,
      );
    }
    final tops = packDashboard([
      for (final child in children)
        (
          column: _data(child).column,
          span: _data(child).span,
          height: child.size.height,
        ),
    ], _spacing);
    var bottom = 0.0;
    var moved = false;
    final visible = [
      for (final child in children) _visibleOffset(_data(child)),
    ];
    for (final (index, child) in children.indexed) {
      final data = _data(child);
      final next = Offset(data.column * step, tops[index]);
      moved |= data.from != null && next != data.offset;
      data.offset = next;
      bottom = bottom < tops[index] + child.size.height
          ? tops[index] + child.size.height
          : bottom;
    }
    for (final (index, child) in children.indexed) {
      final data = _data(child);
      if (data.from == null || _motion == null) {
        data.from = data.offset;
      } else if (moved) {
        data.from = visible[index];
      }
    }
    if (moved && _motion != null && !_starting) {
      _starting = true;
      // Tickers may only start between frames.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _starting = false;
        if (attached) _motion?.forward(from: 0);
      });
    }
    size = constraints.constrain(Size(width, bottom));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    var child = firstChild;
    while (child != null) {
      final data = _data(child);
      context.paintChild(child, offset + _visibleOffset(data));
      child = data.nextSibling;
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    var child = lastChild;
    while (child != null) {
      final data = _data(child), target = child;
      if (result.addWithPaintOffset(
        offset: _visibleOffset(data),
        position: position,
        hitTest: (result, transformed) =>
            target.hitTest(result, position: transformed),
      )) {
        return true;
      }
      child = data.previousSibling;
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final offset = _visibleOffset(_data(child));
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }
}
