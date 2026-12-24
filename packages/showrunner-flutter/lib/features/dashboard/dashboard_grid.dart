import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../design_system/tokens/tokens.dart';
import 'dashboard_board.dart';
import 'layout.dart';

/// A widget ready to be placed on Home.
final class DashboardItem {
  const DashboardItem({
    required this.option,
    required this.title,
    required this.icon,
    required this.builder,
  });

  final DashboardWidgetOption option;
  final String title;
  final Widget icon;
  final WidgetBuilder builder;

  String get id => option.id;
}

/// Shows Home widgets on their grid. While [editing] they can be dragged by
/// their header and resized by their edges; the grid already shows the result
/// during the gesture and reports it through [onChanged] at the end.
class DashboardGrid extends StatefulWidget {
  const DashboardGrid({
    super.key,
    required this.layout,
    required this.items,
    required this.editing,
    required this.onChanged,
  });

  final DashboardLayout layout;

  /// The widgets that exist now, by id. Other placements are left alone.
  final Map<String, DashboardItem> items;
  final bool editing;
  final ValueChanged<DashboardLayout> onChanged;

  static const spacing = 8.0;

  @override
  State<DashboardGrid> createState() => _DashboardGridState();
}

enum _Gesture { move, width, height, size }

/// A drag or resize in progress.
final class _Session {
  _Session(this.gesture, this.item, this.start, this.grab, this.pointer);

  final _Gesture gesture;
  final DashboardItem item;

  /// The tile when the gesture began and where on it the pointer went down.
  final Rect start;
  final Offset grab;

  /// Global, so scrolling the page under a still pointer is noticed.
  Offset pointer;
}

class _DashboardGridState extends State<DashboardGrid>
    with SingleTickerProviderStateMixin {
  /// Below this width widgets are stacked in one column.
  static const _stackingWidth = 760.0;

  /// Narrowest a widget may be made, in pixels.
  static const _minWidth = 240.0;

  /// Heights snap to this many pixels.
  static const _heightStep = 8.0;

  /// Keeps live card state while a widget moves, resizes or enters edit mode.
  final _keys = <String, GlobalKey>{};
  final _board = GlobalKey();
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  );
  EdgeDraggingAutoScroller? _scroller;
  _Session? _session;

  /// The arrangement the gesture in progress would leave behind.
  DashboardLayout? _preview;
  bool _stacked = false;

  DashboardLayout get _layout => _preview ?? widget.layout;

  List<DashboardPlacement> _shown(DashboardLayout layout) => [
    for (final item in layout.placements)
      if (item.isPlaced && widget.items.containsKey(item.id)) item,
  ];

  RenderDashboardBoard get _render =>
      _board.currentContext!.findRenderObject()! as RenderDashboardBoard;

  @override
  void didUpdateWidget(DashboardGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    final session = _session;
    if (session != null &&
        (!widget.editing || !widget.items.containsKey(session.item.id))) {
      _end();
    }
  }

  @override
  void dispose() {
    _scroller?.stopAutoScroll();
    _motion.dispose();
    super.dispose();
  }

  void _start(_Gesture gesture, DashboardItem item, DragStartDetails details) {
    final index = _shown(_layout).indexWhere((shown) => shown.id == item.id);
    final start = _render.tileRects[index];
    final local = _render.globalToLocal(details.globalPosition);
    final scrollable = Scrollable.maybeOf(context);
    _scroller = scrollable == null
        ? null
        : EdgeDraggingAutoScroller(
            scrollable,
            onScrollViewScrolled: _update,
            velocityScalar: 30,
          );
    setState(() {
      _session = _Session(
        gesture,
        item,
        start,
        local - start.topLeft,
        details.globalPosition,
      );
      _preview = widget.layout;
    });
  }

  void _track(DragUpdateDetails details) {
    final session = _session;
    if (session == null) return;
    session.pointer = details.globalPosition;
    _update();
    _scroller?.startAutoScrollIfNecessary(
      Rect.fromCenter(center: session.pointer, width: 1, height: 60),
    );
  }

  void _update() {
    final session = _session;
    if (session == null || !mounted) return;
    final pointer = _render.globalToLocal(session.pointer);
    setState(() {
      _preview = session.gesture == _Gesture.move
          ? _moved(session, pointer - session.grab)
          : _resized(session, pointer - session.start.topLeft - session.grab);
    });
  }

  DashboardLayout _moved(_Session session, Offset topLeft) {
    final id = session.item.id;
    final shown = _shown(_layout);
    final rects = _render.tileRects;
    final tiles = <String, DashboardTile>{
      for (final (index, item) in shown.indexed)
        item.id: (
          column: _stacked ? 0 : item.column,
          span: _stacked ? dashboardColumns : _spanOf(item),
          height: rects[index].height,
        ),
    };
    final tile = tiles.remove(id)!;
    final column = _stacked
        ? 0
        : (topLeft.dx / _render.columnStep).round().clamp(
            0,
            dashboardColumns - tile.span,
          );
    final index = dashboardInsertion(
      tiles.values.toList(),
      (column: column, span: tile.span, height: tile.height),
      topLeft.dy,
      DashboardGrid.spacing,
    );
    return _layout.move(
      id,
      // A stacked page only decides the order.
      column: _stacked
          ? shown.firstWhere((item) => item.id == id).column
          : column,
      before: tiles.keys.elementAtOrNull(index),
    );
  }

  DashboardLayout _resized(_Session session, Offset delta) {
    final id = session.item.id;
    final before = widget.layout.placements.firstWhere((it) => it.id == id);
    final wide =
        !_stacked &&
        (session.gesture == _Gesture.width || session.gesture == _Gesture.size);
    final tall =
        session.gesture == _Gesture.height || session.gesture == _Gesture.size;
    final span =
        ((session.start.width + delta.dx + DashboardGrid.spacing) /
                _render.columnStep)
            .round();
    return widget.layout.resize(
      id,
      span: wide
          ? span.clamp(_minSpan, dashboardColumns - before.column)
          : before.span,
      height: tall
          ? ((session.start.height + delta.dy) / _heightStep).round() *
                _heightStep
          : before.height,
    );
  }

  int get _minSpan => _minSpanFor(_render.columnStep);

  static int _minSpanFor(double columnStep) =>
      ((_minWidth + DashboardGrid.spacing) / columnStep).ceil().clamp(
        1,
        dashboardColumns,
      );

  int _spanOf(DashboardPlacement item) => math.max(item.span, _minSpan);

  void _finish() {
    final preview = _preview;
    final changed =
        preview != null &&
        preview.toStored().toString() != widget.layout.toStored().toString();
    _end();
    if (changed) widget.onChanged(preview);
  }

  void _end() {
    _scroller?.stopAutoScroll();
    _scroller = null;
    if (mounted) {
      setState(() {
        _session = null;
        _preview = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      _stacked = width < _stackingWidth;
      final minSpan = _minSpanFor(
        (width + DashboardGrid.spacing) / dashboardColumns,
      );
      final shown = _shown(_layout);
      final session = _session;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          DashboardBoard(
            key: _board,
            spacing: DashboardGrid.spacing,
            motion: widget.editing ? _motion : null,
            children: [
              for (final (index, item) in shown.indexed)
                _tile(shown, index, item, minSpan),
            ],
          ),
          if (session != null) ...[
            // Keeps the cursor while the pointer is over other widgets.
            Positioned.fill(
              child: MouseRegion(
                cursor: switch (session.gesture) {
                  _Gesture.move => SystemMouseCursors.grabbing,
                  _Gesture.width => SystemMouseCursors.resizeLeftRight,
                  _Gesture.height => SystemMouseCursors.resizeUpDown,
                  _Gesture.size => SystemMouseCursors.resizeUpLeftDownRight,
                },
              ),
            ),
            if (session.gesture == _Gesture.move) _dragLabel(session, width),
          ],
        ],
      );
    },
  );

  DashboardBoardTile _tile(
    List<DashboardPlacement> shown,
    int index,
    DashboardPlacement place,
    int minSpan,
  ) {
    final item = widget.items[place.id]!;
    final span = _stacked ? dashboardColumns : math.max(place.span, minSpan);
    final content = KeyedSubtree(
      key: _keys.putIfAbsent(item.id, GlobalKey.new),
      child: item.builder(context),
    );
    final session = _session;
    final layout = widget.layout;
    void swap(int other) =>
        widget.onChanged(layout.swap(item.id, shown[other].id));
    return DashboardBoardTile(
      key: ValueKey(item.id),
      column: math.min(_stacked ? 0 : place.column, dashboardColumns - span),
      span: span,
      height: place.height,
      child: !widget.editing
          ? content
          : _EditableTile(
              key: ValueKey('dashboard-edit:${item.id}'),
              item: item,
              place: place,
              gesture: session?.item.id == item.id ? session!.gesture : null,
              canResizeWidth: !_stacked,
              onStart: (gesture, details) => _start(gesture, item, details),
              onUpdate: _track,
              onEnd: _finish,
              onCancel: _end,
              onMoveUp: index == 0 ? null : () => swap(index - 1),
              onMoveDown: index == shown.length - 1
                  ? null
                  : () => swap(index + 1),
              onSpan: (span) => widget.onChanged(
                layout.resize(item.id, span: span, height: place.height),
              ),
              onFitHeight: place.height == null
                  ? null
                  : () => widget.onChanged(
                      layout.resize(item.id, span: place.span),
                    ),
              onRemove: () => widget.onChanged(layout.remove(item.id)),
              child: content,
            ),
    );
  }

  Widget _dragLabel(_Session session, double width) {
    final local = _render.globalToLocal(session.pointer);
    return Positioned(
      left: (local.dx + 14).clamp(0, math.max(0, width - 220)),
      top: local.dy + 14,
      child: IgnorePointer(
        child: Material(
          color: ShowRunnerColors.accent,
          borderRadius: BorderRadius.circular(6),
          elevation: 8,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(
                session.item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The widget at its real size with its controls laid over it, so arranging
/// never changes how much room anything takes.
class _EditableTile extends StatelessWidget {
  const _EditableTile({
    super.key,
    required this.item,
    required this.place,
    required this.gesture,
    required this.canResizeWidth,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.onCancel,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onSpan,
    required this.onFitHeight,
    required this.onRemove,
    required this.child,
  });

  final DashboardItem item;
  final DashboardPlacement place;

  /// Set while this widget is the one being moved or resized.
  final _Gesture? gesture;
  final bool canResizeWidth;
  final void Function(_Gesture gesture, DragStartDetails details) onStart;
  final GestureDragUpdateCallback onUpdate;
  final VoidCallback onEnd;
  final VoidCallback onCancel;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final ValueChanged<int> onSpan;
  final VoidCallback? onFitHeight;
  final VoidCallback onRemove;
  final Widget child;

  static const _headerHeight = 34.0, _edge = 10.0;

  @override
  Widget build(BuildContext context) {
    final active = gesture != null, ghost = gesture == _Gesture.move;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _headerHeight + _edge),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          // Card actions are suspended while arranging, but their live state
          // stays mounted.
          IgnorePointer(
            child: Opacity(opacity: ghost ? .45 : .85, child: child),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                key: active ? const ValueKey('dashboard-ghost') : null,
                decoration: BoxDecoration(
                  color: ghost ? ShowRunnerColors.accentSoft : null,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    width: active ? 2 : 1,
                    color: active
                        ? ShowRunnerColors.accentHover
                        : ShowRunnerColors.controlTrackBorder,
                  ),
                ),
              ),
            ),
          ),
          // Kept during the gesture it recognizes; the ghost only hides it.
          Positioned(
            left: 1,
            right: 1,
            top: 1,
            height: _headerHeight,
            child: Opacity(opacity: ghost ? 0 : 1, child: _header()),
          ),
          if (canResizeWidth)
            Positioned(
              key: ValueKey('dashboard-resize-width:${item.id}'),
              right: 0,
              top: _headerHeight,
              bottom: _edge,
              width: _edge,
              child: _handle(
                _Gesture.width,
                SystemMouseCursors.resizeLeftRight,
              ),
            ),
          Positioned(
            key: ValueKey('dashboard-resize-height:${item.id}'),
            left: 0,
            right: _edge * 2,
            bottom: 0,
            height: _edge,
            child: _handle(_Gesture.height, SystemMouseCursors.resizeUpDown),
          ),
          Positioned(
            key: ValueKey('dashboard-resize:${item.id}'),
            right: 0,
            bottom: 0,
            width: _edge * 2,
            height: _edge * 2,
            child: _handle(
              canResizeWidth ? _Gesture.size : _Gesture.height,
              canResizeWidth
                  ? SystemMouseCursors.resizeUpLeftDownRight
                  : SystemMouseCursors.resizeUpDown,
              child: const CustomPaint(painter: _CornerPainter()),
            ),
          ),
          if (active && !ghost)
            Positioned.fill(
              child: Center(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xf01f2430),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: ShowRunnerColors.accentHover),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      child: Text(
                        '${place.span} of $dashboardColumns columns · '
                        '${switch (place.height) {
                          final height? => '${height.round()} px',
                          _ => 'fits content',
                        }}',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _handle(_Gesture gesture, MouseCursor cursor, {Widget? child}) =>
      MouseRegion(
        cursor: cursor,
        child: _DragArea(
          onStart: (details) => onStart(gesture, details),
          onUpdate: onUpdate,
          onEnd: onEnd,
          onCancel: onCancel,
          child: child ?? const SizedBox.expand(),
        ),
      );

  Widget _header() => Material(
    color: ShowRunnerColors.panelHeader,
    borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
    child: Row(
      children: [
        Expanded(
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: _DragArea(
              key: ValueKey('dashboard-move:${item.id}'),
              onStart: (details) => onStart(_Gesture.move, details),
              onUpdate: onUpdate,
              onEnd: onEnd,
              onCancel: onCancel,
              child: Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6),
                    child: Icon(
                      Icons.drag_indicator,
                      size: 18,
                      color: ShowRunnerColors.textMuted,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        _button('Move ${item.title} up', Icons.arrow_upward, onMoveUp),
        _button('Move ${item.title} down', Icons.arrow_downward, onMoveDown),
        MenuAnchor(
          menuChildren: [
            for (final (label, span) in const [
              ('Quarter width', 3),
              ('Third width', 4),
              ('Half width', 6),
              ('Two thirds width', 8),
              ('Full width', dashboardColumns),
            ])
              MenuItemButton(
                leadingIcon: _check(place.span == span),
                onPressed: () => onSpan(span),
                child: Text(label),
              ),
            const Divider(),
            MenuItemButton(
              leadingIcon: _check(onFitHeight == null),
              onPressed: onFitHeight,
              child: const Text('Fit height to content'),
            ),
          ],
          builder: (context, menu, _) => _button(
            'Resize ${item.title}',
            Icons.aspect_ratio,
            () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
        _button('Remove ${item.title}', Icons.close, onRemove),
        const SizedBox(width: 3),
      ],
    ),
  );

  static Widget _check(bool selected) =>
      Icon(selected ? Icons.check : null, size: 16);

  Widget _button(String tooltip, IconData icon, VoidCallback? onPressed) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 16),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 28, height: 28),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );
}

/// Starts dragging on contact, ahead of the page's own scrolling.
class _DragArea extends StatelessWidget {
  const _DragArea({
    super.key,
    required this.onStart,
    required this.onUpdate,
    required this.onEnd,
    required this.onCancel,
    required this.child,
  });

  final GestureDragStartCallback onStart;
  final GestureDragUpdateCallback onUpdate;
  final VoidCallback onEnd;
  final VoidCallback onCancel;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {
      _ImmediatePan: GestureRecognizerFactoryWithHandlers<_ImmediatePan>(
        _ImmediatePan.new,
        (pan) => pan
          ..onStart = onStart
          ..onUpdate = onUpdate
          ..onEnd = ((_) => onEnd())
          ..onCancel = onCancel,
      ),
    },
    child: child,
  );
}

class _ImmediatePan extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _CornerPainter extends CustomPainter {
  const _CornerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = ShowRunnerColors.textMuted
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final reach in const [5.0, 10.0]) {
      canvas.drawLine(
        Offset(size.width - 4, size.height - 4 - reach),
        Offset(size.width - 4 - reach, size.height - 4),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(_CornerPainter oldDelegate) => false;
}
