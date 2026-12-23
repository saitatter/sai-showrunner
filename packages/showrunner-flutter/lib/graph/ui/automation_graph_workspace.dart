import 'automation_graph_toolbar.dart';
import 'automation_graph_inspector.dart';
import 'automation_node_picker.dart';
import 'automation_execution_bar.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:sai_nodes/sai_nodes.dart'
    show
        NodeEditor,
        GraphMenuAction,
        GraphMenuTarget,
        GraphNodePickerRequest,
        ConnectionRouting,
        GraphSceneBuilder;
import 'package:sai_nodes_core/sai_nodes_core.dart';

import '../../components/data_inputs/resource_schema.dart';
import '../controller/automation_editor_controller.dart';
import '../controller/automation_clipboard.dart';
import '../controller/graph_arrange.dart';
import '../controller/graph_groups.dart';
import '../domain/automation_document.dart';
import '../execution/showrunner_execution_visual_adapter.dart';
import 'automation_group_frame.dart';
import 'automation_node_style.dart';
import 'showrunner_node_widgets.dart';

/// Product palette, inspector and run controls around the generic canvas.
class AutomationGraphWorkspace extends StatefulWidget {
  const AutomationGraphWorkspace({
    super.key,
    required this.editor,
    this.onRun,
    this.execution,
    this.resourceOptionsLoader,
    this.onRunNode,
  });
  final AutomationEditorController editor;
  final Future<void> Function(AutomationDocument document)? onRun;
  final ShowrunnerExecutionVisualAdapter? execution;
  final ResourceOptionsLoader? resourceOptionsLoader;
  final Future<void> Function(String nodeId)? onRunNode;
  @override
  State<AutomationGraphWorkspace> createState() =>
      AutomationGraphWorkspaceState();
}

class AutomationGraphWorkspaceState extends State<AutomationGraphWorkspace> {
  AutomationEditorController get editor => widget.editor;
  bool inspector = true, snapping = false, running = false;
  Object? _runOwner;
  BuildContext? _inspectorSheetContext;
  ConnectionRouting routing = ConnectionRouting.bezier;
  GraphSize viewport = const GraphSize(800, 600);
  final _canvas = GlobalKey();
  @override
  void initState() {
    super.initState();
    editor.addListener(_changed);
  }

  @override
  void didUpdateWidget(AutomationGraphWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.editor != editor) {
      oldWidget.editor.removeListener(_changed);
      editor.addListener(_changed);
      _runOwner = null;
      running = false;
      final sheet = _inspectorSheetContext;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (sheet != null && sheet.mounted) {
          final route = ModalRoute.of(sheet);
          if (route != null && route.isActive) {
            Navigator.of(sheet).removeRoute(route);
          }
        }
      });
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    editor.removeListener(_changed);
    super.dispose();
  }

  void _error(Object error) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Graph action could not be completed. Check the configuration and retry.',
          ),
        ),
      );
    }
  }

  void fitGraph() => _fit();
  Future<void> _findNode() async {
    final owner = editor;
    var query = '';
    final selected = await showDialog<(String, String)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) {
          final matches = [
            for (final space in owner.document.graph.spaces.values)
              for (final node in space.nodes.values)
                if ('${space.nodePresentations[node.id]?.title ?? ''} ${node.id} ${node.type} ${node.data}'
                    .toLowerCase()
                    .contains(query.toLowerCase()))
                  (space, node),
          ];
          return AlertDialog(
            title: const Text('Find in graph'),
            content: SizedBox(
              width: 520,
              height: 420,
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Search graph nodes',
                    ),
                    onChanged: (value) => refresh(() => query = value),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final (space, node) in matches)
                          ListTile(
                            title: Text(
                              space.nodePresentations[node.id]?.title ??
                                  node.type,
                            ),
                            subtitle: Text('${space.id} · ${node.id}'),
                            onTap: () =>
                                Navigator.pop(context, (space.id, node.id)),
                          ),
                        if (matches.isEmpty)
                          const ListTile(title: Text('No matching nodes')),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          );
        },
      ),
    );
    if (!mounted || selected == null || !identical(owner, editor)) return;
    _focusNode(selected.$1, selected.$2);
  }

  void _focusNode(String spaceId, String nodeId) {
    final space = editor.graph.document.spaces[spaceId];
    if (space == null) return;
    if (editor.graph.activeSpaceId != spaceId) {
      editor.graph.setActiveSpace(spaceId);
    }
    if (!space.nodes.containsKey(nodeId)) return _fit();
    editor.graph.select(GraphSelection(nodes: {nodeId}));
    editor.graph.focusNodes({nodeId}, _nodeBounds(), viewport);
  }

  void _group({GraphPoint? at}) {
    editor.createGroup(
      _nodeBounds(),
      emptyAt:
          at ??
          editor.graph.camera.viewportToWorld(
            GraphPoint(viewport.width / 2 - 210, viewport.height / 2 - 130),
          ),
    );
  }

  void _fitGroup(String id) =>
      editor.graph.fitFrame(id, _nodeBounds(), padding: groupPadding);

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
          onSelected: _group,
        ),
        'rename-frame' => action.copyWith(label: 'Rename group'),
        'fit-frame' => action.copyWith(
          label: 'Fit group to its nodes',
          onSelected: () => _fitGroup(target.frameId!),
        ),
        'auto-fit' => action.copyWith(
          label: 'Ungroup',
          icon: Icons.deselect,
          onSelected: () => editor.removeGroup(target.frameId!),
        ),
        _ => action,
      },
    if (!actions.any((action) => action.id == 'frame'))
      GraphMenuAction(
        id: 'new-group',
        label: 'Add node group',
        icon: Icons.select_all,
        section: 3,
        onSelected: () => _group(at: target.position),
      ),
  ]..sort((a, b) => a.section.compareTo(b.section));

  AutomationGraphInspector _inspector(
    AutomationEditorController editor, {
    required VoidCallback onClose,
  }) => AutomationGraphInspector(
    editor: editor,
    execution: widget.execution,
    onRunNode: widget.onRunNode == null ? null : _runFromNode,
    onError: _error,
    onFocusNode: _focusNode,
    onGroup: _group,
    onFitGroup: _fitGroup,
    onClose: onClose,
    resourceOptionsLoader: widget.resourceOptionsLoader,
  );

  Future<void> _toggleInspector() async {
    final width = (context.findRenderObject() as RenderBox?)?.size.width ?? 800;
    if (width >= 660) {
      setState(() => inspector = !inspector);
      return;
    }
    final changes = ValueNotifier(0);
    void changed() => changes.value++;
    final currentEditor = editor;
    currentEditor.addListener(changed);
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (context) {
          _inspectorSheetContext = context;
          return SizedBox(
            height: MediaQuery.sizeOf(context).height * .8,
            child: ListenableBuilder(
              listenable: changes,
              builder: (context, _) => _inspector(
                currentEditor,
                onClose: () => Navigator.of(context).pop(),
              ),
            ),
          );
        },
      );
    } finally {
      _inspectorSheetContext = null;
      currentEditor.removeListener(changed);
      changes.dispose();
    }
  }

  Map<String, GraphRect> _nodeBounds() => {
    for (final node in GraphSceneBuilder().build(editor.graph).nodes.values)
      node.node.id: node.geometry.bounds,
  };

  void _fit() => editor.graph.fitSpace(_nodeBounds(), viewport);

  void _zoom(double factor) => editor.graph.setCamera(
    editor.graph.camera.zoomAt(
      GraphPoint(viewport.width / 2, viewport.height / 2),
      factor,
    ),
  );

  void _arrange(GraphArrangement arrangement) {
    final graph = editor.graph;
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
    if (arrangement == GraphArrangement.tidy) _fit();
  }

  Future<GraphNode?> _pick(
    GraphNodePickerRequest request, {
    Offset? anchor,
    AutomationNodeFilter filter = AutomationNodeFilter.all,
  }) async {
    final owner = editor;
    final space = owner.graph.activeSpaceId;
    final canvas = _canvas.currentContext?.findRenderObject() as RenderBox?;
    final local = owner.graph.camera.worldToViewport(request.position);
    final node = await showAutomationNodePicker(
      context,
      editor: owner,
      initialFilter: filter,
      anchor: canvas?.localToGlobal(anchor ?? Offset(local.x, local.y)),
    );
    if (!mounted ||
        !identical(owner, editor) ||
        owner.graph.activeSpaceId != space) {
      return null;
    }
    return node;
  }

  Future<void> _add({
    AutomationNodeFilter filter = AutomationNodeFilter.all,
  }) async {
    var position = editor.graph.camera.viewportToWorld(
      GraphPoint(viewport.width / 2 - 130, viewport.height / 2 - 80),
    );
    // Repeated adds cascade instead of hiding the previous node.
    final taken = editor.graph.activeSpace!.nodePresentations.values;
    while (taken.any((view) => view.position.distanceTo(position) < 16)) {
      position = position + const GraphPoint(32, 32);
    }
    final node = await _pick(
      GraphNodePickerRequest(position: position),
      anchor: const Offset(10, 10),
      filter: filter,
    );
    if (node == null || !mounted) return;
    editor.graph.execute(
      AddNodeCommand(
        editor.graph.activeSpaceId!,
        node,
        presentation: NodePresentation(nodeId: node.id, position: position),
      ),
      label: 'Add node',
    );
    editor.graph.select(GraphSelection(nodes: {node.id}));
  }

  Future<void> _run() async {
    if (running || widget.onRun == null) return;
    final owner = editor;
    final lease = Object();
    _runOwner = lease;
    setState(() => running = true);
    try {
      await widget.onRun!(owner.document);
    } catch (error) {
      if (mounted && identical(owner, editor) && identical(lease, _runOwner)) {
        _error(error);
      }
    } finally {
      if (mounted && identical(lease, _runOwner)) {
        _runOwner = null;
        setState(() => running = false);
      }
    }
  }

  Future<void> _runFromNode(String nodeId) async {
    if (running || widget.onRunNode == null) return;
    final owner = editor;
    final lease = Object();
    _runOwner = lease;
    setState(() => running = true);
    try {
      await widget.onRunNode!(nodeId);
    } catch (error) {
      if (mounted && identical(owner, editor) && identical(lease, _runOwner)) {
        _error(error);
      }
    } finally {
      if (mounted && identical(lease, _runOwner)) {
        _runOwner = null;
        setState(() => running = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final graph = editor.graph;
    final connected = {
      for (final edge
          in graph.activeSpace?.connections.values ??
              const <GraphConnection>[]) ...[
        (edge.from.nodeId, edge.from.portId),
        (edge.to.nodeId, edge.to.portId),
      ],
    };
    return Column(
      children: [
        AutomationGraphToolbar(
          editor: editor,
          snapping: snapping,
          routing: routing,
          inspector: inspector,
          running: running,
          onAdd: _add,
          onFit: _fit,
          onZoom: _zoom,
          onResetZoom: () => _zoom(1 / graph.camera.zoom),
          onArrange: _arrange,
          onGroup: _group,
          onFind: _findNode,
          onToggleSnapping: () => setState(() => snapping = !snapping),
          onRoutingChanged: (value) => setState(() => routing = value),
          onToggleInspector: _toggleInspector,
          onRun: widget.onRun == null ? null : _run,
        ),
        if (graph.resolution.diagnostics.isNotEmpty)
          Material(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.warning_amber),
              title: Text(
                '${graph.resolution.diagnostics.length} graph issue(s)',
              ),
              subtitle: Text(
                graph.resolution.diagnostics.first.message,
                maxLines: 2,
              ),
              onTap: _showDiagnostics,
            ),
          ),
        if (widget.execution case final execution?)
          AutomationExecutionBar(execution: execution),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showInspector = inspector && constraints.maxWidth >= 660;
              viewport = GraphSize(
                constraints.maxWidth - (showInspector ? 320 : 0),
                constraints.maxHeight,
              );
              return Row(
                children: [
                  Expanded(
                    child: CallbackShortcuts(
                      bindings: {
                        for (final meta in [false, true])
                          SingleActivator(
                            LogicalKeyboardKey.keyG,
                            control: !meta,
                            meta: meta,
                          ): _group,
                      },
                      child: NodeEditor(
                        key: _canvas,
                        controller: graph,
                        theme: automationGraphTheme,
                        captureFragment: editor.captureFragment,
                        pasteFragment: editor.pasteFragment,
                        onFind: () => unawaited(_findNode()),
                        nodeBuilder: (context, node) => ShowrunnerNodeCard(
                          node: node,
                          editor: editor,
                          onRun:
                              widget.onRunNode != null &&
                                  AutomationNodeGroup.of(node.node.type) ==
                                      AutomationNodeGroup.trigger
                              ? () => unawaited(_runFromNode(node.node.id))
                              : null,
                        ),
                        portBuilder: (context, node, port) => ShowrunnerPortDot(
                          port: port,
                          connected: connected.contains((
                            node.node.id,
                            port.id,
                          )),
                        ),
                        frameBuilder: (context, frame) => AutomationGroupFrame(
                          group: frame,
                          selected: graph.selection.frames.contains(frame.id),
                        ),
                        contextMenuActions: _contextMenu,
                        connectionSnapDistance: 44,
                        overlays: [
                          Positioned(
                            left: 12,
                            bottom: 12,
                            child: _GraphStatus(editor: editor),
                          ),
                          if (graph.activeSpace?.nodes.isEmpty ?? false)
                            Center(
                              child: _EmptyGraphHint(
                                onAddTrigger: () =>
                                    _add(filter: AutomationNodeFilter.triggers),
                              ),
                            ),
                        ],
                        executionSource: widget.execution,
                        onCreateNode: (request) => _pick(request),
                        onError: _error,
                        routing: routing,
                        snapToGrid: snapping,
                      ),
                    ),
                  ),
                  if (showInspector)
                    SizedBox(
                      width: 320,
                      child: _inspector(
                        editor,
                        onClose: () => setState(() => inspector = false),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  void _showDiagnostics() {
    final owner = editor;
    final issues = List.of(owner.graph.resolution.diagnostics);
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
                    subtitle: Text(
                      '${issue.spaceId ?? ''} · ${issue.entityId}',
                    ),
                    onTap: () {
                      final sid = issue.spaceId;
                      if (mounted && identical(owner, editor) && sid != null) {
                        _focusNode(sid, issue.entityId);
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
}

class _GraphStatus extends StatelessWidget {
  const _GraphStatus({required this.editor});
  final AutomationEditorController editor;

  @override
  Widget build(BuildContext context) {
    final graph = editor.graph;
    final nodes = graph.activeSpace?.nodes.length ?? 0;
    final connections = graph.activeSpace?.connections.length ?? 0;
    final issues = graph.resolution.diagnostics.length;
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
              issues == 0 ? Icons.check_circle_outline : Icons.warning_amber,
              size: 14,
              color: issues == 0
                  ? const Color(0xff69c8a3)
                  : const Color(0xffffc46b),
            ),
            const SizedBox(width: 6),
            Text(
              issues == 0 ? 'Graph healthy' : 'Needs attention',
              style: TextStyle(
                color: issues == 0
                    ? const Color(0xff69c8a3)
                    : const Color(0xffffc46b),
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
            Text(editor.isDirty ? 'Unsaved changes' : 'Saved', style: muted),
          ],
        ),
      ),
    );
  }
}

class _EmptyGraphHint extends StatelessWidget {
  const _EmptyGraphHint({required this.onAddTrigger});
  final VoidCallback onAddTrigger;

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
      const Text(
        'Choose what starts it, or right-click the canvas to add any node.',
        textAlign: TextAlign.center,
        style: TextStyle(color: Color(0xffa7afc2), fontSize: 13),
      ),
      const SizedBox(height: 14),
      OutlinedButton.icon(
        onPressed: onAddTrigger,
        icon: const Icon(Icons.bolt, size: 18),
        label: const Text('Add a trigger'),
      ),
    ],
  );
}
