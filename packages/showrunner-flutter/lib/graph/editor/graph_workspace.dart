import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes/sai_nodes.dart'
    show
        ConnectionRouting,
        GraphExecutionVisualSource,
        GraphMenuAction,
        GraphMenuTarget,
        GraphNodePickerRequest,
        GraphNodeViewModel,
        GraphSceneBuilder,
        NodeEditor;
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../components/app_feedback.dart';
import '../controller/graph_arrange.dart';
import '../controller/graph_groups.dart';
import 'graph_editor_adapter.dart';
import 'graph_editor_style.dart';
import 'graph_error_message.dart';
import 'graph_group_frame.dart';
import 'graph_node_card.dart';
import 'graph_node_choice.dart';
import 'graph_node_menu.dart';
import 'graph_node_search.dart';
import 'graph_toolbar.dart';
import 'graph_workspace_commands.dart';

/// The graph editor shared by automations and shaders: toolbar, canvas, node
/// menu, groups, search and inspector. Hosts describe their nodes through
/// [adapter] and fill the slots with controls only they need.
class GraphWorkspace extends StatefulWidget {
  const GraphWorkspace({
    super.key,
    required this.adapter,
    required this.inspectorBuilder,
    required this.status,
    this.title,
    this.toolbarStart = const [],
    this.toolbarTools = const [],
    this.toolbarEnd = const [],
    this.banner,
    this.palette,
    this.paletteOpen = true,
    this.footer,
    this.emptyHint,
    this.nodeAction,
    this.executionSource,
    this.captureFragment,
    this.pasteFragment,
  });
  final GraphEditorAdapter adapter;
  final Widget Function(GraphWorkspaceCommands workspace, VoidCallback onClose)
  inspectorBuilder;

  /// Names the editor where nothing around it does, as in a dialog.
  final String? title;

  /// Last part of the status line, such as `Saved`.
  final String status;
  final List<Widget> toolbarStart, toolbarTools, toolbarEnd;

  /// Shown between the toolbar and the canvas.
  final Widget? banner;

  /// Panel at the left of the canvas, shown while there is room for it.
  final Widget? palette;
  final bool paletteOpen;
  final Widget? footer;
  final Widget? emptyHint;

  /// Control in a node's header, or null for none.
  final Widget? Function(GraphNodeViewModel node)? nodeAction;
  final GraphExecutionVisualSource? executionSource;
  final GraphFragment Function()? captureFragment;
  final void Function(GraphFragment fragment)? pasteFragment;

  @override
  State<GraphWorkspace> createState() => GraphWorkspaceState();
}

class GraphWorkspaceState extends State<GraphWorkspace>
    implements GraphWorkspaceCommands {
  static const _inspectorWidth = 320.0, _paletteWidth = 230.0;

  /// Narrower than this, the inspector opens as a sheet over the canvas.
  static const _inlineInspectorWidth = 660.0;
  static const _inlinePaletteWidth = 900.0;

  final _canvas = GlobalKey();
  bool _inspector = true;
  bool _snapping = false;
  ConnectionRouting _routing = ConnectionRouting.bezier;
  GraphSize _viewport = const GraphSize(800, 600);
  BuildContext? _inspectorSheet;

  GraphEditorAdapter get adapter => widget.adapter;
  @override
  GraphController get graph => adapter.graph;
  @override
  bool get inspectorOpen => _inspector;
  @override
  bool get snapping => _snapping;
  @override
  ConnectionRouting get routing => _routing;

  @override
  void initState() {
    super.initState();
    graph.addListener(_changed);
  }

  @override
  void didUpdateWidget(GraphWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.adapter.graph != graph) {
      oldWidget.adapter.graph.removeListener(_changed);
      graph.addListener(_changed);
    }
    if (oldWidget.adapter.session == adapter.session) return;
    final sheet = _inspectorSheet;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (sheet == null || !sheet.mounted) return;
      final route = ModalRoute.of(sheet);
      if (route != null && route.isActive) {
        Navigator.of(sheet).removeRoute(route);
      }
    });
  }

  @override
  void dispose() {
    graph.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Whether work started for [session] may still change this graph.
  bool _isCurrent(Object session) =>
      mounted && identical(session, adapter.session);

  @override
  void showError(Object error) {
    if (!mounted) return;
    showAppFeedback(
      context,
      graphErrorMessage(error),
      severity: FeedbackSeverity.error,
    );
  }

  Map<String, GraphRect> _nodeBounds() => {
    for (final node in GraphSceneBuilder().build(graph).nodes.values)
      node.node.id: node.geometry.bounds,
  };

  @override
  void fitGraph() => graph.fitSpace(_nodeBounds(), _viewport);

  @override
  void zoom(double factor) => graph.setCamera(
    graph.camera.zoomAt(
      GraphPoint(_viewport.width / 2, _viewport.height / 2),
      factor,
    ),
  );

  @override
  void resetZoom() => zoom(1 / graph.camera.zoom);
  @override
  void toggleSnapping() => setState(() => _snapping = !_snapping);
  @override
  void setRouting(ConnectionRouting value) => setState(() => _routing = value);

  @override
  void arrange(GraphArrangement arrangement) {
    final space = graph.activeSpace;
    if (space == null) return;
    var bounds = _nodeBounds();
    if (arrangement != GraphArrangement.tidy) {
      bounds = {for (final id in graph.selection.nodes) id: ?bounds[id]};
    }
    final positions = {
      for (final entry in arrangeGraph(arrangement, space, bounds).entries)
        if (entry.value.x != bounds[entry.key]!.left ||
            entry.value.y != bounds[entry.key]!.top)
          entry.key: entry.value,
    };
    if (positions.isEmpty) return;
    graph.execute(MoveNodesCommand(space.id, positions), label: 'Arrange');
    if (arrangement == GraphArrangement.tidy) fitGraph();
  }

  @override
  void focusNode(String spaceId, String nodeId) {
    final space = graph.document.spaces[spaceId];
    if (space == null) return;
    if (graph.activeSpaceId != spaceId) graph.setActiveSpace(spaceId);
    if (!space.nodes.containsKey(nodeId)) return fitGraph();
    graph.select(GraphSelection(nodes: {nodeId}));
    graph.focusNodes({nodeId}, _nodeBounds(), _viewport);
  }

  @override
  Future<void> findNode() async {
    final session = adapter.session;
    final selected = await showGraphNodeSearch(context, adapter);
    if (selected == null || !_isCurrent(session)) return;
    focusNode(selected.$1, selected.$2);
  }

  /// Groups the selected nodes, or adds an empty group at [at].
  @override
  void group({GraphPoint? at}) {
    graph.createGroup(
      _nodeBounds(),
      emptyAt:
          at ??
          graph.camera.viewportToWorld(
            GraphPoint(_viewport.width / 2 - 210, _viewport.height / 2 - 130),
          ),
    );
  }

  @override
  void fitGroup(String id) =>
      graph.fitFrame(id, _nodeBounds(), padding: groupPadding);

  /// The canvas calls these frames; authors know them as node groups.
  List<GraphMenuAction> _contextMenu(
    GraphMenuTarget target,
    List<GraphMenuAction> actions,
  ) => [
    for (final action in actions)
      switch (action.id) {
        'frame' => GraphMenuAction(
          id: action.id,
          label: 'Group selection',
          icon: action.icon,
          shortcut: 'Ctrl+G',
          section: action.section,
          onSelected: group,
        ),
        'rename-frame' => action.copyWith(label: 'Rename group'),
        'fit-frame' => action.copyWith(
          label: 'Fit group to its nodes',
          onSelected: () => fitGroup(target.frameId!),
        ),
        'auto-fit' => action.copyWith(
          label: 'Ungroup',
          icon: Icons.deselect,
          onSelected: () => graph.removeGroup(target.frameId!),
        ),
        _ => action,
      },
    if (!actions.any((action) => action.id == 'frame'))
      GraphMenuAction(
        id: 'new-group',
        label: 'Add node group',
        icon: Icons.select_all,
        section: 3,
        onSelected: () => group(at: target.position),
      ),
  ]..sort((a, b) => a.section.compareTo(b.section));

  Future<GraphNode?> _pick(
    GraphNodePickerRequest request, {
    Offset? anchor,
    GraphNodeFilter? filter,
  }) async {
    final session = adapter.session;
    final owner = graph;
    final space = owner.activeSpaceId;
    final canvas = _canvas.currentContext?.findRenderObject() as RenderBox?;
    final local = owner.camera.worldToViewport(request.position);
    final node = await showGraphNodeMenu(
      context,
      adapter: adapter,
      initialFilter: filter,
      anchor: canvas?.localToGlobal(anchor ?? Offset(local.x, local.y)),
    );
    return _isCurrent(session) && owner.activeSpaceId == space ? node : null;
  }

  /// Repeated adds cascade instead of hiding the previous node.
  GraphPoint _freePosition() {
    var position = graph.camera.viewportToWorld(
      GraphPoint(_viewport.width / 2 - 130, _viewport.height / 2 - 80),
    );
    final taken = graph.activeSpace!.nodePresentations.values;
    while (taken.any((view) => view.position.distanceTo(position) < 16)) {
      position = position + const GraphPoint(32, 32);
    }
    return position;
  }

  @override
  Future<void> addNode({GraphNodeFilter? filter}) async {
    final position = _freePosition();
    final node = await _pick(
      GraphNodePickerRequest(position: position),
      anchor: const Offset(10, 10),
      filter: filter,
    );
    if (node != null) insertNode(node, at: position);
  }

  void insertNode(GraphNode node, {GraphPoint? at}) {
    graph.execute(
      AddNodeCommand(
        graph.activeSpaceId!,
        node,
        presentation: NodePresentation(
          nodeId: node.id,
          position: at ?? _freePosition(),
        ),
      ),
      label: 'Add node',
    );
    graph.select(GraphSelection(nodes: {node.id}));
  }

  @override
  Future<void> toggleInspector() async {
    final width = (context.findRenderObject() as RenderBox?)?.size.width ?? 800;
    if (width >= _inlineInspectorWidth) {
      setState(() => _inspector = !_inspector);
      return;
    }
    final changes = ValueNotifier(0);
    void changed() => changes.value++;
    final owner = graph;
    final builder = widget.inspectorBuilder;
    owner.addListener(changed);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) {
          _inspectorSheet = context;
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * .8,
            child: ListenableBuilder(
              listenable: changes,
              builder: (context, _) =>
                  builder(this, () => Navigator.of(context).pop()),
            ),
          );
        },
      );
    } finally {
      _inspectorSheet = null;
      owner.removeListener(changed);
      changes.dispose();
    }
  }

  void _showDiagnostics() {
    final session = adapter.session;
    final issues = List.of(adapter.issues);
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Graph issues'),
          content: SizedBox(
            width: 600,
            height: 400,
            child: ListView(
              children: [
                for (final issue in issues)
                  ListTile(
                    title: Text(issue.message),
                    subtitle: switch (_issueLocation(issue)) {
                      final location? => Text(location),
                      _ => null,
                    },
                    onTap: () {
                      final spaceId = issue.spaceId;
                      if (spaceId != null && _isCurrent(session)) {
                        focusNode(spaceId, issue.entityId);
                      }
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  String? _issueLocation(GraphDiagnostic issue) {
    final space = graph.document.spaces[issue.spaceId];
    if (space == null) return null;
    final node = space.nodes[issue.entityId];
    final name = adapter.spaceName(space.id);
    return node == null ? name : '${adapter.nodeTitle(space, node)} · $name';
  }

  @override
  Widget build(BuildContext context) {
    final issues = adapter.issues;
    return Column(
      children: [
        GraphToolbar(
          workspace: this,
          title: widget.title,
          start: widget.toolbarStart,
          tools: widget.toolbarTools,
          end: widget.toolbarEnd,
        ),
        if (issues.isNotEmpty)
          Material(
            color: const Color(0xff2b2519),
            child: ListTile(
              dense: true,
              leading: const Icon(
                Icons.warning_amber,
                color: Color(0xffffc46b),
              ),
              textColor: const Color(0xffe4e8f2),
              title: Text(
                issues.length == 1
                    ? '1 graph issue'
                    : '${issues.length} graph issues',
              ),
              subtitle: Text(issues.first.message, maxLines: 2),
              onTap: _showDiagnostics,
            ),
          ),
        ?widget.banner,
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final inspector =
                  _inspector && constraints.maxWidth >= _inlineInspectorWidth;
              final palette =
                  widget.palette != null &&
                  widget.paletteOpen &&
                  constraints.maxWidth >= _inlinePaletteWidth;
              _viewport = GraphSize(
                constraints.maxWidth -
                    (inspector ? _inspectorWidth : 0) -
                    (palette ? _paletteWidth : 0),
                constraints.maxHeight,
              );
              return Row(
                children: [
                  // Hiding the palette keeps its search text.
                  if (widget.palette case final child?)
                    SizedBox(
                      width: palette ? _paletteWidth : 0,
                      child: Offstage(offstage: !palette, child: child),
                    ),
                  Expanded(child: _buildCanvas()),
                  if (inspector)
                    SizedBox(
                      width: _inspectorWidth,
                      child: widget.inspectorBuilder(
                        this,
                        () => setState(() => _inspector = false),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        ?widget.footer,
      ],
    );
  }

  Widget _buildCanvas() {
    final connected = {
      for (final edge
          in graph.activeSpace?.connections.values ??
              const <GraphConnection>[]) ...[
        (edge.from.nodeId, edge.from.portId),
        (edge.to.nodeId, edge.to.portId),
      ],
    };
    return CallbackShortcuts(
      bindings: {
        for (final meta in [false, true])
          SingleActivator(LogicalKeyboardKey.keyG, control: !meta, meta: meta):
              group,
      },
      child: NodeEditor(
        key: _canvas,
        controller: graph,
        theme: graphEditorTheme,
        captureFragment: widget.captureFragment,
        pasteFragment: widget.pasteFragment,
        onFind: () => unawaited(findNode()),
        nodeBuilder: (context, node) => GraphNodeCard(
          node: node,
          adapter: adapter,
          action: widget.nodeAction?.call(node),
        ),
        portBuilder: (context, node, port) => GraphPortDot(
          port: port,
          color: adapter.portColor(port),
          connected: connected.contains((node.node.id, port.id)),
        ),
        frameBuilder: (context, frame) => GraphGroupFrame(
          group: frame,
          selected: graph.selection.frames.contains(frame.id),
        ),
        contextMenuActions: _contextMenu,
        connectionSnapDistance: 44,
        overlays: [
          Positioned(
            left: 12,
            bottom: 12,
            child: _GraphStatus(
              graph: graph,
              healthy: adapter.issues.isEmpty,
              status: widget.status,
            ),
          ),
          if (graph.activeSpace?.nodes.isEmpty ?? false)
            if (widget.emptyHint case final hint?) Center(child: hint),
        ],
        executionSource: widget.executionSource,
        onCreateNode: _pick,
        onError: showError,
        routing: _routing,
        snapToGrid: _snapping,
      ),
    );
  }
}

class _GraphStatus extends StatelessWidget {
  const _GraphStatus({
    required this.graph,
    required this.healthy,
    required this.status,
  });
  final GraphController graph;
  final bool healthy;
  final String status;

  @override
  Widget build(BuildContext context) {
    final nodes = graph.activeSpace?.nodes.length ?? 0;
    final connections = graph.activeSpace?.connections.length ?? 0;
    final color = healthy ? const Color(0xff69c8a3) : const Color(0xffffc46b);
    const muted = TextStyle(color: Color(0xffa7afc2), fontSize: 12);
    return IgnorePointer(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xe6171a22),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xff32384a)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              healthy ? Icons.check_circle_outline : Icons.warning_amber,
              size: 14,
              color: color,
            ),
            const SizedBox(width: 6),
            Text(
              healthy ? 'Graph healthy' : 'Needs attention',
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '$nodes ${nodes == 1 ? 'node' : 'nodes'} · '
              '$connections ${connections == 1 ? 'connection' : 'connections'}',
              style: muted,
            ),
            const SizedBox(width: 10),
            Text(status, style: muted),
          ],
        ),
      ),
    );
  }
}

/// Centred message for a graph without nodes.
class GraphEmptyHint extends StatelessWidget {
  const GraphEmptyHint({
    super.key,
    required this.message,
    required this.action,
    required this.icon,
    required this.onPressed,
  });
  final String message;
  final String action;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'This graph is empty',
        style: TextStyle(
          color: Color(0xffe4e8f2),
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: Color(0xffa7afc2), fontSize: 13),
      ),
      const SizedBox(height: 14),
      OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        label: Text(action),
      ),
    ],
  );
}
