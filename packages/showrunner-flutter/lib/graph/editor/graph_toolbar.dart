import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes/sai_nodes.dart' show ConnectionRouting;
import '../../design_system/tokens/tokens.dart';
import '../controller/graph_arrange.dart';
import 'graph_workspace_commands.dart';

/// Commands every graph editor offers, with room for the host's own.
class GraphToolbar extends StatelessWidget {
  const GraphToolbar({
    super.key,
    required this.workspace,
    this.title,
    this.start = const [],
    this.tools = const [],
    this.end = const [],
  });
  final GraphWorkspaceCommands workspace;
  final String? title;

  /// Host controls after `Add node`, after the shared tools, and at the right.
  final List<Widget> start, tools, end;

  @override
  Widget build(BuildContext context) {
    final graph = workspace.graph;
    final selected = graph.selection.nodes.length;
    final left = [
      if (title case final title?)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
        ),
      FilledButton.icon(
        key: const ValueKey('graph-add-node'),
        onPressed: workspace.addNode,
        style: graphToolbarButtonStyle,
        icon: const Icon(Icons.add, size: 18),
        label: const Text('Add node'),
      ),
      ...start,
      GraphToolGroup([
        GraphToolButton(
          tooltip: 'Undo',
          icon: Icons.undo,
          onPressed: graph.canUndo ? graph.undo : null,
        ),
        GraphToolButton(
          tooltip: 'Redo',
          icon: Icons.redo,
          onPressed: graph.canRedo ? graph.redo : null,
        ),
      ]),
      GraphToolGroup([
        GraphToolButton(
          tooltip: 'Zoom out',
          icon: Icons.remove,
          onPressed: () => workspace.zoom(1 / 1.2),
        ),
        Tooltip(
          message: 'Reset zoom to 100%',
          child: InkWell(
            mouseCursor: SystemMouseCursors.click,
            onTap: workspace.resetZoom,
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
        GraphToolButton(
          tooltip: 'Zoom in',
          icon: Icons.add,
          onPressed: () => workspace.zoom(1.2),
        ),
        GraphToolButton(
          tooltip: 'Fit graph',
          icon: Icons.fit_screen_outlined,
          onPressed: workspace.fitGraph,
        ),
      ]),
      GraphToolGroup([
        GraphToolButton(
          tooltip: 'Snap to grid',
          icon: Icons.grid_4x4,
          selected: workspace.snapping,
          onPressed: workspace.toggleSnapping,
        ),
        GraphToolButton(
          tooltip: selected == 0
              ? 'Add a node group'
              : 'Group selected nodes (Ctrl+G)',
          icon: Icons.select_all,
          onPressed: workspace.group,
        ),
        GraphToolMenu<GraphArrangement>(
          tooltip: 'Arrange nodes',
          icon: Icons.auto_awesome_mosaic_outlined,
          onSelected: workspace.arrange,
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
        GraphToolMenu<ConnectionRouting>(
          tooltip: 'Connection style',
          icon: Icons.polyline_outlined,
          onSelected: workspace.setRouting,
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
                      child: value == workspace.routing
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
      ...tools,
    ];
    final right = [
      GraphToolGroup([
        GraphToolButton(
          tooltip: 'Find in graph',
          icon: Icons.search,
          onPressed: workspace.findNode,
        ),
        GraphToolButton(
          tooltip: 'Inspector',
          icon: Icons.tune,
          selected: workspace.inspectorOpen,
          onPressed: workspace.toggleInspector,
        ),
      ]),
      ...end,
    ];
    return Material(
      color: ShowRunnerColors.panel,
      shape: const Border(
        bottom: BorderSide(color: ShowRunnerColors.panelBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: LayoutBuilder(
          builder: (context, constraints) {
            Widget wrap(List<Widget> children) => Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 7,
              children: children,
            );
            // Too narrow for two sides: everything flows in one block.
            if (constraints.maxWidth <
                MediaQuery.textScalerOf(context).scale(760)) {
              return Align(
                alignment: Alignment.centerLeft,
                child: wrap([...left, ...right]),
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: wrap(left)),
                for (final tool in right) ...[const SizedBox(width: 8), tool],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Size of the text buttons that sit next to the tool groups.
const graphToolbarButtonStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(0, 34)),
  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

const graphToolbarTextStyle = TextStyle(
  color: Color(0xffe4e8f2),
  fontFamily: ShowRunnerTypography.uiFontFamily,
  fontSize: 13,
);

class GraphToolGroup extends StatelessWidget {
  const GraphToolGroup(this.children, {super.key});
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

class GraphToolButton extends StatelessWidget {
  const GraphToolButton({
    super.key,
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

class GraphToolMenu<T> extends StatelessWidget {
  const GraphToolMenu({
    super.key,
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
