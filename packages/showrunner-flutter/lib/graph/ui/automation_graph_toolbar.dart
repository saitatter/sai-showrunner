import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes/sai_nodes.dart' show ConnectionRouting;
import '../../design_system/tokens/tokens.dart';
import '../controller/automation_editor_controller.dart';
import '../controller/graph_arrange.dart';
import '../domain/automation_document.dart';
import '../../design_system/controls/controls.dart';

class AutomationGraphToolbar extends StatelessWidget {
  const AutomationGraphToolbar({
    super.key,
    required this.editor,
    required this.snapping,
    required this.routing,
    required this.inspector,
    required this.running,
    required this.onAdd,
    required this.onFit,
    required this.onZoom,
    required this.onResetZoom,
    required this.onFind,
    required this.onArrange,
    required this.onGroup,
    required this.onToggleSnapping,
    required this.onRoutingChanged,
    required this.onToggleInspector,
    this.onRun,
  });
  final AutomationEditorController editor;
  final bool snapping, inspector, running;
  final ConnectionRouting routing;
  final VoidCallback onAdd,
      onGroup,
      onFit,
      onResetZoom,
      onFind,
      onToggleSnapping,
      onToggleInspector;
  final ValueChanged<double> onZoom;
  final ValueChanged<GraphArrangement> onArrange;
  final ValueChanged<ConnectionRouting> onRoutingChanged;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    final graph = editor.graph;
    final selected = graph.selection.nodes.length;
    final left = [
      FilledButton.icon(
        key: const ValueKey('graph-add-node'),
        onPressed: onAdd,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add node'),
      ),
      _ToolGroup([
        _ToolButton(
          tooltip: 'Undo',
          icon: Icons.undo,
          onPressed: graph.canUndo ? graph.undo : null,
        ),
        _ToolButton(
          tooltip: 'Redo',
          icon: Icons.redo,
          onPressed: graph.canRedo ? graph.redo : null,
        ),
      ]),
      _ToolGroup([
        _ToolButton(
          tooltip: 'Zoom out',
          icon: Icons.remove,
          onPressed: () => onZoom(1 / 1.2),
        ),
        Tooltip(
          message: 'Reset zoom to 100%',
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            onTap: onResetZoom,
            child: SizedBox(
              width: 46,
              height: 32,
              child: Center(
                child: Text(
                  '${(graph.camera.zoom * 100).round()}%',
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            ),
          ),
        ),
        _ToolButton(
          tooltip: 'Zoom in',
          icon: Icons.add,
          onPressed: () => onZoom(1.2),
        ),
        _ToolButton(
          tooltip: 'Fit graph',
          icon: Icons.fit_screen_outlined,
          onPressed: onFit,
        ),
      ]),
      _ToolGroup([
        _ToolButton(
          tooltip: 'Snap to grid',
          icon: Icons.grid_4x4,
          selected: snapping,
          onPressed: onToggleSnapping,
        ),
        _ToolButton(
          tooltip: selected == 0
              ? 'Add a node group'
              : 'Group selected nodes (Ctrl+G)',
          icon: Icons.select_all,
          onPressed: onGroup,
        ),
        _ToolMenu<GraphArrangement>(
          tooltip: 'Arrange nodes',
          icon: Icons.auto_awesome_mosaic_outlined,
          onSelected: onArrange,
          items: [
            for (final (value, label, needed) in const [
              (GraphArrangement.tidy, 'Tidy up the graph', 0),
              (GraphArrangement.alignTops, 'Align selected in a row', 2),
              (GraphArrangement.alignLefts, 'Align selected in a column', 2),
              (GraphArrangement.distribute, 'Space selected evenly', 3),
            ])
              PopupMenuItem(
                height: 32,
                value: value,
                enabled: selected >= needed,
                child: Text(label),
              ),
          ],
        ),
        _ToolMenu<ConnectionRouting>(
          tooltip: 'Connection style',
          icon: Icons.polyline_outlined,
          onSelected: onRoutingChanged,
          items: [
            for (final (value, label) in const [
              (ConnectionRouting.bezier, 'Curved'),
              (ConnectionRouting.orthogonal, 'Right angles'),
              (ConnectionRouting.straight, 'Straight'),
            ])
              PopupMenuItem(
                height: 32,
                value: value,
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: value == routing
                          ? const Icon(
                              Icons.check,
                              size: 16,
                              color: ShowRunnerColors.accentText,
                            )
                          : null,
                    ),
                    Text(label),
                  ],
                ),
              ),
          ],
        ),
      ]),
      _ToolGroup([
        Padding(
          padding: const EdgeInsets.only(left: 10, right: 4),
          child: SrDropdown<String>(
            key: const ValueKey('graph-space'),
            value: graph.activeSpaceId,
            isDense: true,
            iconSize: 18,
            underline: const SizedBox.shrink(),
            style: const TextStyle(
              color: Color(0xffe4e8f2),
              fontFamily: ShowRunnerTypography.uiFontFamily,
              fontSize: 13,
            ),
            items: [
              const DropdownMenuItem(
                value: mainAutomationSpace,
                child: Text('Main graph'),
              ),
              for (final signature in editor.document.subgraphs.values)
                DropdownMenuItem(
                  value: signature.spaceId,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Tooltip(
                      message: signature.name,
                      child: Text(
                        signature.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
            ],
            onChanged: (value) {
              if (value != null) graph.setActiveSpace(value);
            },
          ),
        ),
        _ToolButton(
          tooltip: 'New subgraph',
          icon: Icons.account_tree_outlined,
          onPressed: () => editor.createSubgraph(),
        ),
      ]),
    ];
    final right = [
      _ToolGroup([
        _ToolButton(
          tooltip: 'Find in graph',
          icon: Icons.search,
          onPressed: onFind,
        ),
        _ToolButton(
          tooltip: 'Inspector',
          icon: Icons.tune,
          selected: inspector,
          onPressed: onToggleInspector,
        ),
      ]),
      TextButton.icon(
        onPressed:
            onRun != null && !running && graph.resolution.diagnostics.isEmpty
            ? onRun
            : null,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: const Color(0xff8fe39b),
        ),
        icon: Icon(
          running ? Icons.hourglass_empty : Icons.play_arrow,
          size: 18,
        ),
        label: const Text('Run'),
      ),
    ];
    return Material(
      color: ShowRunnerColors.panel,
      shape: const Border(
        bottom: BorderSide(color: ShowRunnerColors.panelBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 7,
                children: left,
              ),
            ),
            for (final tool in right) ...[const SizedBox(width: 8), tool],
          ],
        ),
      ),
    );
  }
}

class _ToolGroup extends StatelessWidget {
  const _ToolGroup(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xff1b1e27),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(6),
      side: const BorderSide(color: Color(0xff2f3546)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(1),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    ),
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.selected = false,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    isSelected: selected,
    onPressed: onPressed,
    icon: Icon(icon, size: 18),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 34, height: 32),
    style: IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      foregroundColor: selected ? Colors.white : const Color(0xffc3c9d8),
      disabledForegroundColor: const Color(0xff555d70),
      backgroundColor: selected ? ShowRunnerColors.accent : null,
    ),
  );
}

class _ToolMenu<T> extends StatelessWidget {
  const _ToolMenu({
    required this.tooltip,
    required this.icon,
    required this.items,
    required this.onSelected,
  });
  final String tooltip;
  final IconData icon;
  final List<PopupMenuEntry<T>> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: tooltip,
    position: PopupMenuPosition.under,
    onSelected: onSelected,
    itemBuilder: (context) => items,
    child: SizedBox(
      width: 44,
      height: 32,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: const Color(0xffc3c9d8)),
          const Icon(
            Icons.arrow_drop_down,
            size: 16,
            color: ShowRunnerColors.textMuted,
          ),
        ],
      ),
    ),
  );
}
