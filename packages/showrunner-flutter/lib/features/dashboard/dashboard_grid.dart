import 'package:material_ui/material_ui.dart';

import '../../design_system/tokens/tokens.dart';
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

/// Lays out Home widgets in order, pairing neighbouring half-width ones, and
/// exposes reorder, width and remove controls while [editing].
class DashboardGrid extends StatefulWidget {
  const DashboardGrid({
    super.key,
    required this.items,
    required this.editing,
    required this.onMove,
    required this.onRemove,
    required this.onToggleWidth,
  });

  final List<(DashboardItem, DashboardWidgetWidth)> items;
  final bool editing;
  final void Function(String id, String target) onMove;
  final ValueChanged<String> onRemove;
  final ValueChanged<String> onToggleWidth;

  static const spacing = 8.0;

  /// Below this width half-size widgets are stacked instead of paired.
  static const _pairingWidth = 760.0;

  @override
  State<DashboardGrid> createState() => _DashboardGridState();
}

class _DashboardGridState extends State<DashboardGrid> {
  /// Keeps live card state while a widget changes row, size or edit mode.
  final _keys = <String, GlobalKey>{};

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final pairing = constraints.maxWidth >= DashboardGrid._pairingWidth;
      final rows = <List<int>>[];
      var openHalf = false;
      for (final (index, (_, width)) in widget.items.indexed) {
        final half = pairing && width == DashboardWidgetWidth.half;
        if (half && openHalf) {
          rows.last.add(index);
          openHalf = false;
        } else {
          rows.add([index]);
          openHalf = half;
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (row, indexes) in rows.indexed) ...[
            if (row > 0) const SizedBox(height: DashboardGrid.spacing),
            indexes.length == 1
                ? _tile(indexes.single)
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _tile(indexes.first)),
                      const SizedBox(width: DashboardGrid.spacing),
                      Expanded(child: _tile(indexes.last)),
                    ],
                  ),
          ],
        ],
      );
    },
  );

  Widget _tile(int index) {
    final (item, width) = widget.items[index];
    final content = KeyedSubtree(
      key: _keys.putIfAbsent(item.id, GlobalKey.new),
      child: item.builder(context),
    );
    if (!widget.editing) return content;
    return _EditableTile(
      key: ValueKey('dashboard-edit:${item.id}'),
      item: item,
      width: width,
      onDropped: (id) => widget.onMove(id, item.id),
      onMoveUp: index == 0
          ? null
          : () => widget.onMove(item.id, widget.items[index - 1].$1.id),
      onMoveDown: index == widget.items.length - 1
          ? null
          : () => widget.onMove(item.id, widget.items[index + 1].$1.id),
      onToggleWidth: () => widget.onToggleWidth(item.id),
      onRemove: () => widget.onRemove(item.id),
      child: content,
    );
  }
}

class _EditableTile extends StatelessWidget {
  const _EditableTile({
    super.key,
    required this.item,
    required this.width,
    required this.onDropped,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onToggleWidth,
    required this.onRemove,
    required this.child,
  });

  final DashboardItem item;
  final DashboardWidgetWidth width;
  final ValueChanged<String> onDropped;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;
  final VoidCallback onToggleWidth;
  final VoidCallback onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) => DragTarget<String>(
    onWillAcceptWithDetails: (details) => details.data != item.id,
    onAcceptWithDetails: (details) => onDropped(details.data),
    builder: (context, candidates, _) => AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      decoration: BoxDecoration(
        color: candidates.isEmpty
            ? ShowRunnerColors.panelHeader
            : ShowRunnerColors.accentSoft,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: candidates.isEmpty
              ? ShowRunnerColors.controlTrackBorder
              : ShowRunnerColors.accentHover,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Draggable<String>(
                  data: item.id,
                  dragAnchorStrategy: pointerDragAnchorStrategy,
                  feedback: _DragLabel(item: item),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Row(
                      children: [
                        const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            Icons.drag_indicator,
                            size: 18,
                            color: ShowRunnerColors.textMuted,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            'Drag to move',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: ShowRunnerColors.textMuted,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              _button('Move ${item.title} up', Icons.arrow_upward, onMoveUp),
              _button(
                'Move ${item.title} down',
                Icons.arrow_downward,
                onMoveDown,
              ),
              _button(
                width == DashboardWidgetWidth.half
                    ? 'Make ${item.title} full width'
                    : 'Make ${item.title} half width',
                width == DashboardWidgetWidth.half
                    ? Icons.width_full_outlined
                    : Icons.width_normal_outlined,
                onToggleWidth,
              ),
              _button('Remove ${item.title}', Icons.close, onRemove),
            ],
          ),
          // Card actions are suspended while arranging, but their live state
          // stays mounted.
          IgnorePointer(child: Opacity(opacity: .7, child: child)),
        ],
      ),
    ),
  );

  Widget _button(String tooltip, IconData icon, VoidCallback? onPressed) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 17),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 30, height: 30),
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );
}

class _DragLabel extends StatelessWidget {
  const _DragLabel({required this.item});

  final DashboardItem item;

  @override
  Widget build(BuildContext context) => Material(
    color: ShowRunnerColors.accent,
    borderRadius: BorderRadius.circular(6),
    elevation: 8,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        item.title,
        style: const TextStyle(color: Colors.white, fontSize: 13),
      ),
    ),
  );
}
