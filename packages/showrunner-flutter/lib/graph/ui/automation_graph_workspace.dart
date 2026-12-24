import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../components/data_inputs/resource_schema.dart';
import '../../design_system/controls/controls.dart';
import '../../design_system/tokens/tokens.dart';
import '../controller/automation_clipboard.dart';
import '../controller/automation_editor_controller.dart';
import '../definitions/graph_types.dart';
import '../domain/automation_document.dart';
import '../editor/graph_toolbar.dart';
import '../editor/graph_workspace.dart';
import '../execution/execution_visual_adapter.dart';
import 'automation_execution_bar.dart';
import 'automation_graph_adapter.dart';
import 'automation_graph_inspector.dart';
import 'automation_node_style.dart';

/// Automations in the shared graph editor, with subgraphs and run controls.
class AutomationGraphWorkspace extends StatefulWidget {
  const AutomationGraphWorkspace({
    super.key,
    required this.editor,
    this.onRun,
    this.execution,
    this.resourceOptionsLoader,
    this.onRunNode,
    this.listensForTriggers = true,
  });
  final AutomationEditorController editor;

  /// Whether the triggers in this graph start it. Only profiles listen for
  /// events; other automations are started by something else.
  final bool listensForTriggers;
  final Future<void> Function(AutomationDocument document)? onRun;
  final ExecutionVisualAdapter? execution;
  final ResourceOptionsLoader? resourceOptionsLoader;
  final Future<void> Function(String nodeId)? onRunNode;
  @override
  State<AutomationGraphWorkspace> createState() =>
      AutomationGraphWorkspaceState();
}

class AutomationGraphWorkspaceState extends State<AutomationGraphWorkspace> {
  AutomationEditorController get editor => widget.editor;
  final _workspace = GlobalKey<GraphWorkspaceState>();

  /// The run shown as in progress; null while nothing runs.
  Object? _run;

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
      _run = null;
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

  void fitGraph() => _workspace.currentState?.fitGraph();

  Future<void> _start(Future<void> Function() run) async {
    if (_run != null) return;
    final lease = Object();
    setState(() => _run = lease);
    try {
      await run();
    } catch (error) {
      if (mounted && identical(lease, _run)) {
        _workspace.currentState?.showError(error);
      }
    } finally {
      if (mounted && identical(lease, _run)) setState(() => _run = null);
    }
  }

  Future<void> _runNode(String nodeId) =>
      _start(() => widget.onRunNode!(nodeId));

  @override
  Widget build(BuildContext context) {
    final adapter = AutomationGraphAdapter(editor);
    final canRun =
        widget.onRun != null &&
        _run == null &&
        editor.graph.resolution.diagnostics.isEmpty;
    return GraphWorkspace(
      key: _workspace,
      adapter: adapter,
      status: editor.isDirty ? 'Unsaved changes' : 'Saved',
      captureFragment: editor.captureFragment,
      pasteFragment: editor.pasteFragment,
      executionSource: widget.execution,
      toolbarTools: [_spaces()],
      toolbarEnd: [
        TextButton.icon(
          onPressed: canRun
              ? () => _start(() => widget.onRun!(editor.document))
              : null,
          style: graphToolbarButtonStyle.merge(
            TextButton.styleFrom(foregroundColor: const Color(0xff8fe39b)),
          ),
          icon: Icon(
            _run == null ? Icons.play_arrow : Icons.hourglass_empty,
            size: 18,
          ),
          label: const Text('Run'),
        ),
      ],
      banner: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!widget.listensForTriggers && _hasTrigger) const _TriggerNotice(),
          if (widget.execution case final execution?)
            AutomationExecutionBar(execution: execution),
        ],
      ),
      emptyHint: widget.listensForTriggers
          ? GraphEmptyHint(
              message:
                  'Choose what starts it, or right-click the canvas to add any '
                  'node.',
              action: 'Add a trigger',
              icon: Icons.bolt,
              onPressed: () => _workspace.currentState?.addNode(
                filter: automationTriggerFilter,
              ),
            )
          : GraphEmptyHint(
              message:
                  'Add the steps to run. To start them from an event, call this '
                  'automation from a profile.',
              action: 'Add a node',
              icon: Icons.add,
              onPressed: () => _workspace.currentState?.addNode(),
            ),
      nodeAction: (node) =>
          widget.onRunNode != null &&
              AutomationNodeGroup.of(node.node.type) ==
                  AutomationNodeGroup.trigger
          ? _RunButton(onPressed: () => unawaited(_runNode(node.node.id)))
          : null,
      inspectorBuilder: (workspace, onClose) => AutomationGraphInspector(
        adapter: adapter,
        workspace: workspace,
        execution: widget.execution,
        onRunNode: widget.onRunNode == null ? null : _runNode,
        onClose: onClose,
        resourceOptionsLoader: widget.resourceOptionsLoader,
      ),
    );
  }

  bool get _hasTrigger =>
      editor.graph.document.spaces[mainAutomationSpace]?.nodes.values.any(
        (node) => automationNodeKind(node.type) == 'trigger',
      ) ??
      false;

  Widget _spaces() => GraphToolGroup([
    Padding(
      padding: const EdgeInsets.only(left: 10, right: 4),
      child: SrDropdown<String>(
        key: const ValueKey('graph-space'),
        value: editor.graph.activeSpaceId,
        isDense: true,
        iconSize: 18,
        underline: const SizedBox.shrink(),
        style: graphToolbarTextStyle,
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
          if (value != null) editor.graph.setActiveSpace(value);
        },
      ),
    ),
    GraphToolButton(
      tooltip: 'New subgraph',
      icon: Icons.account_tree_outlined,
      onPressed: () => editor.createSubgraph(),
    ),
  ]);
}

class _TriggerNotice extends StatelessWidget {
  const _TriggerNotice();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      color: ShowRunnerColors.panel,
      border: Border(bottom: BorderSide(color: ShowRunnerColors.panelBorder)),
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: ShowRunnerColors.textMuted),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Triggers only work inside a profile. This automation starts '
              'with Run or when something calls it, such as a Run Automation '
              'node in a profile.',
              style: TextStyle(color: ShowRunnerColors.textMuted, fontSize: 12),
            ),
          ),
        ],
      ),
    ),
  );
}

class _RunButton extends StatelessWidget {
  const _RunButton({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'Run from this node',
    child: InkResponse(
      onTap: onPressed,
      radius: 14,
      mouseCursor: SystemMouseCursors.click,
      child: const Padding(
        padding: EdgeInsets.all(3),
        child: Icon(Icons.play_circle_fill, size: 20, color: Color(0xff69c878)),
      ),
    ),
  );
}
