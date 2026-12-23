import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../components/data_inputs/resource_schema.dart';
import '../../design_system/controls/controls.dart';
import '../../design_system/tokens/tokens.dart';
import '../../persistence/document_revision.dart';
import '../../runtime/execution_trace.dart';
import '../controller/automation_editor_controller.dart';
import '../controller/graph_groups.dart';
import '../definitions/showrunner_node_catalog.dart';
import '../domain/automation_document.dart';
import '../execution/showrunner_execution_visual_adapter.dart';
import 'automation_execution_path.dart';
import 'automation_graph_schema_input.dart';
import 'automation_inspector_card.dart';
import 'automation_node_style.dart';
import 'automation_parameter_dialog.dart';
import 'graph_value_input.dart';

/// Context panel for the canvas selection: a title naming what is selected,
/// then one card per concern.
class AutomationGraphInspector extends StatelessWidget {
  const AutomationGraphInspector({
    super.key,
    required this.editor,
    required this.onError,
    required this.onFocusNode,
    required this.onGroup,
    required this.onFitGroup,
    required this.onClose,
    this.execution,
    this.resourceOptionsLoader,
    this.onRunNode,
  });
  final AutomationEditorController editor;
  final ValueChanged<Object> onError;
  final void Function(String spaceId, String nodeId) onFocusNode;
  final VoidCallback onGroup;
  final ValueChanged<String> onFitGroup;
  final VoidCallback onClose;
  final ShowrunnerExecutionVisualAdapter? execution;
  final ResourceOptionsLoader? resourceOptionsLoader;
  final Future<void> Function(String nodeId)? onRunNode;

  GraphController get graph => editor.graph;

  @override
  Widget build(BuildContext context) {
    final space = graph.activeSpace;
    final selection = graph.selection;
    final node = space?.nodes[selection.nodes.firstOrNull];
    final group = space?.frames[selection.frames.firstOrNull];
    final connection = space?.connections[selection.connections.firstOrNull];
    final signature = editor.activeSubgraph;
    final (eyebrow, title, cards) = switch (null) {
      _ when space != null && selection.nodes.length > 1 => (
        'Selection',
        '${selection.nodes.length} nodes',
        [_selectionCard()],
      ),
      _ when space != null && node != null => (
        AutomationNodeGroup.of(node.type) == AutomationNodeGroup.flow
            ? 'Node'
            : AutomationNodeGroup.of(node.type).label,
        _nodeLabel(space, node),
        _nodeCards(space, node),
      ),
      _ when group != null => (
        'Node group',
        group.title.isEmpty ? 'Untitled group' : group.title,
        [_groupCard(group)],
      ),
      _ when space != null && connection != null => (
        'Connection',
        connection.kind == GraphConnectionKind.control ? 'Flow' : 'Value',
        [_connectionCard(space, connection)],
      ),
      _ => (
        signature == null ? 'Automation' : 'Subgraph',
        'Select a node',
        [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Click a node to edit it. Right-click the canvas to add nodes, '
              'groups and comments.',
              style: TextStyle(color: ShowRunnerColors.textMuted, height: 1.4),
            ),
          ),
          if (signature == null)
            _automationCard()
          else
            _subgraphCard(context, signature),
        ],
      ),
    };
    final issues = graph.resolution.diagnostics;
    return Material(
      color: ShowRunnerColors.panel,
      shape: const Border(
        left: BorderSide(color: ShowRunnerColors.panelBorder),
      ),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _Header(
            eyebrow: eyebrow,
            title: title,
            color: node == null || selection.nodes.length > 1
                ? ShowRunnerColors.primary
                : AutomationNodeGroup.of(node.type).color,
            onClose: onClose,
          ),
          ...cards,
          if (issues.isNotEmpty)
            AutomationInspectorCard(
              title: 'Graph Health',
              icon: Icons.warning_amber,
              iconColor: const Color(0xffffc46b),
              trailing: '${issues.length}',
              children: [
                for (final issue in issues.take(20))
                  _LinkRow(
                    title: issue.message,
                    maxLines: 3,
                    onTap: issue.spaceId == null
                        ? null
                        : () => onFocusNode(issue.spaceId!, issue.entityId),
                  ),
              ],
            ),
          _subgraphsCard(),
          if (execution case final execution?)
            AutomationExecutionPath(
              execution: execution,
              labelOf: (step) {
                final space = graph.document.spaces[_spaceOf(step)];
                final node = space?.nodes[step.nodeId];
                return space == null || node == null
                    ? step.nodeId
                    : _nodeLabel(space, node);
              },
              onSelect: (step) => onFocusNode(_spaceOf(step), step.nodeId),
            ),
        ],
      ),
    );
  }

  static String _spaceOf(ExecutionNodeRef step) => switch (step.scope) {
    MainGraphScope() => mainAutomationSpace,
    SubgraphScope(:final id) => 'space:subgraph:$id',
  };

  String _typeLabel(GraphSpace space, GraphNode node) =>
      editor.definitions.definitions[node.type]?.label(
        NodeDefinitionContext(
          document: graph.document,
          space: space,
          node: node,
        ),
      ) ??
      node.type;

  String _nodeLabel(GraphSpace space, GraphNode node) =>
      switch (space.nodePresentations[node.id]?.title) {
        final title? when title.isNotEmpty => title,
        _ => _typeLabel(space, node),
      };

  List<Widget> _nodeCards(GraphSpace space, GraphNode node) {
    final structure = graph.resolution.structures[space.id]?[node.id];
    final plugin = automationNodePlugin(node.type);
    final fields = structure?.fields ?? const <ResolvedField>[];
    return [
      AutomationInspectorCard(
        key: ValueKey('${node.id}/details'),
        title: 'Details',
        icon: Icons.info_outline,
        children: [
          GraphValueInput(
            key: ValueKey('${node.id}/title'),
            field: ResolvedField(
              id: 'title',
              label: 'Title',
              kind: GraphFieldKind.string,
            ),
            value: space.nodePresentations[node.id]?.title,
            onChanged: (value) => graph.execute(
              SetNodeTitleCommand(space.id, node.id, value as String),
              label: 'Rename node',
              coalesceKey: (node.id, 'title'),
            ),
          ),
          const SizedBox(height: 12),
          AutomationInspectorFact('Type', _typeLabel(space, node)),
          AutomationInspectorFact(
            'Source',
            AutomationNodeCategory.of(node.type)?.label ??
                (plugin == null
                    ? 'Unknown'
                    : editor.definitions.plugins.findPlugin(plugin)?.name ??
                          plugin),
          ),
          AutomationInspectorFact('ID', node.id),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AutomationInspectorButton(
                label: 'Set as entry node',
                icon: Icons.flag_outlined,
                onPressed: () {
                  try {
                    editor.setEntry(node.id);
                  } catch (error) {
                    onError(error);
                  }
                },
              ),
              if (onRunNode != null)
                AutomationInspectorButton(
                  label: 'Run from this node',
                  icon: Icons.play_arrow,
                  onPressed: () => onRunNode!(node.id),
                ),
            ],
          ),
        ],
      ),
      AutomationInspectorCard(
        key: ValueKey('${node.id}/configure'),
        title: 'Configure',
        icon: Icons.tune,
        children: [
          if (structure == null)
            const Text(
              'Definition unavailable. Node data and connections are preserved.',
            )
          else if (fields.isEmpty)
            const Text(
              'This node has no settings.',
              style: TextStyle(color: ShowRunnerColors.textMuted),
            ),
          for (final (index, field) in fields.indexed) ...[
            if (index > 0) const SizedBox(height: 14),
            _field(node, field),
          ],
        ],
      ),
    ];
  }

  Widget _selectionCard() => AutomationInspectorCard(
    title: 'Selected nodes',
    icon: Icons.select_all,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          AutomationInspectorButton(
            label: 'Group',
            icon: Icons.select_all,
            onPressed: onGroup,
          ),
          AutomationInspectorButton(
            label: 'Delete',
            icon: Icons.delete_outline,
            onPressed: graph.deleteSelection,
          ),
        ],
      ),
    ],
  );

  Widget _connectionCard(GraphSpace space, GraphConnection connection) {
    String end(PortRef ref) {
      final node = space.nodes[ref.nodeId];
      final port = graph.resolution.structures[space.id]?[ref.nodeId]?.port(
        ref.portId,
      );
      return '${node == null ? ref.nodeId : _nodeLabel(space, node)}'
          ' · ${port?.label ?? ref.portId}';
    }

    return AutomationInspectorCard(
      key: ValueKey('${connection.id}/connection'),
      title: 'Details',
      icon: Icons.polyline_outlined,
      children: [
        AutomationInspectorFact('From', end(connection.from)),
        AutomationInspectorFact('To', end(connection.to)),
        Align(
          alignment: Alignment.centerLeft,
          child: AutomationInspectorButton(
            label: 'Delete connection',
            icon: Icons.link_off,
            onPressed: graph.deleteSelection,
          ),
        ),
      ],
    );
  }

  Widget _groupCard(GraphFrame group) {
    final nodes = group.memberNodeIds.length;
    return AutomationInspectorCard(
      key: ValueKey('${group.id}/group'),
      title: 'Group',
      icon: Icons.select_all,
      trailing: '$nodes ${nodes == 1 ? 'node' : 'nodes'}',
      children: [
        GraphValueInput(
          key: ValueKey('${group.id}/title'),
          field: ResolvedField(
            id: 'title',
            label: 'Name',
            kind: GraphFieldKind.string,
          ),
          value: group.title,
          onChanged: (value) => editor.updateGroup(
            group.id,
            (group) => group.copyWith(title: value as String),
            label: 'Rename group',
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Color',
          style: TextStyle(color: ShowRunnerColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (name, color) in groupColors)
              _Swatch(
                name: name,
                color: Color(color),
                selected: groupColor(group) == color,
                onTap: () => editor.setGroupColor(group.id, color),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(child: Text('Resize to fit its nodes')),
            SrCompactSwitch(
              label: 'Resize to fit its nodes',
              value: group.autoFit,
              onChanged: (value) => editor.updateGroup(
                group.id,
                (group) => group.copyWith(autoFit: value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Drag nodes into the group to add them, or out to remove them.',
          style: TextStyle(color: ShowRunnerColors.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AutomationInspectorButton(
              label: 'Fit now',
              icon: Icons.fit_screen_outlined,
              onPressed: nodes == 0 ? null : () => onFitGroup(group.id),
            ),
            AutomationInspectorButton(
              label: 'Ungroup',
              icon: Icons.deselect,
              onPressed: () => editor.removeGroup(group.id),
            ),
            AutomationInspectorButton(
              label: 'Delete with nodes',
              icon: Icons.delete_outline,
              onPressed: () => editor.removeGroup(group.id, withNodes: true),
            ),
          ],
        ),
      ],
    );
  }

  Widget _automationCard() => AutomationInspectorCard(
    title: 'Automation',
    icon: Icons.settings_outlined,
    children: [
      GraphValueInput(
        field: ResolvedField(
          id: 'name',
          label: 'Automation name',
          kind: GraphFieldKind.string,
        ),
        value: editor.document.metadata['name'],
        onChanged: (value) =>
            editor.updateMetadata({...editor.document.metadata, 'name': value}),
      ),
      const SizedBox(height: 12),
      GraphValueInput(
        field: ResolvedField(
          id: 'queue',
          label: 'Queue ID (optional)',
          kind: GraphFieldKind.string,
        ),
        value: editor.document.settings['queue'],
        onChanged: (value) => editor.updateSettings({
          ...editor.document.settings,
          'queue': value,
        }),
      ),
    ],
  );

  Widget _subgraphCard(BuildContext context, AutomationSubgraph signature) =>
      AutomationInspectorCard(
        key: ValueKey('${signature.id}/signature'),
        title: 'Signature',
        icon: Icons.account_tree_outlined,
        children: [
          GraphValueInput(
            key: ValueKey('${signature.id}/name'),
            field: ResolvedField(
              id: 'name',
              label: 'Subgraph name',
              kind: GraphFieldKind.string,
            ),
            value: signature.name,
            onChanged: (value) => editor.updateSubgraph(
              signature.copyWith(name: value as String),
            ),
          ),
          for (final output in [false, true]) ...[
            const SizedBox(height: 14),
            Text(
              output ? 'Outputs' : 'Parameters',
              style: const TextStyle(
                color: ShowRunnerColors.textMuted,
                fontSize: 12,
              ),
            ),
            for (final parameter
                in output ? signature.outputs : signature.parameters)
              Row(
                children: [
                  Expanded(
                    child: _LinkRow(
                      title: parameter.name,
                      subtitle: parameter.type,
                      onTap: () => _addParameter(
                        context,
                        signature,
                        output,
                        original: parameter,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove ${parameter.name}',
                    icon: const Icon(Icons.close, size: 16),
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        _removeParameter(signature, parameter.id, output),
                  ),
                ],
              ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: AutomationInspectorButton(
                onPressed: () => _addParameter(context, signature, output),
                icon: Icons.add,
                label: output ? 'Add output' : 'Add parameter',
              ),
            ),
          ],
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: AutomationInspectorButton(
              onPressed: () => editor.deleteSubgraph(signature.id),
              icon: Icons.delete_outline,
              label: 'Delete subgraph',
            ),
          ),
        ],
      );

  Widget _subgraphsCard() {
    final signatures = editor.document.subgraphs.values.toList();
    String count(int value, String noun) =>
        '$value ${value == 1 ? noun : '${noun}s'}';
    return AutomationInspectorCard(
      key: const ValueKey('subgraphs'),
      title: 'Subgraphs',
      icon: Icons.account_tree_outlined,
      trailing: signatures.isEmpty ? null : '${signatures.length}',
      children: [
        for (final signature in signatures)
          _LinkRow(
            title: signature.name,
            subtitle: [
              count(signature.parameters.length, 'parameter'),
              count(signature.outputs.length, 'output'),
              count(
                graph.document.spaces[signature.spaceId]?.nodes.length ?? 0,
                'node',
              ),
            ].join(', '),
            selected: signature.spaceId == graph.activeSpaceId,
            onTap: () => graph.setActiveSpace(signature.spaceId),
          ),
        if (graph.activeSpaceId != mainAutomationSpace)
          _LinkRow(
            title: 'Back to the main graph',
            onTap: () => graph.setActiveSpace(mainAutomationSpace),
          ),
        if (signatures.isEmpty)
          const Text(
            'Reuse a set of nodes by placing it in a subgraph.',
            style: TextStyle(color: ShowRunnerColors.textMuted, fontSize: 12.5),
          ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: AutomationInspectorButton(
            label: 'Create subgraph',
            icon: Icons.add,
            onPressed: editor.createSubgraph,
          ),
        ),
      ],
    );
  }

  Widget _field(GraphNode node, ResolvedField field) {
    Object? value = node.data;
    for (final key in field.dataPath) {
      value = value is Map ? value[key] : null;
    }
    final schema = editor.definitions.schemaForField(node.type, field);
    void changed(Object? value) => editor.updateField(node.id, field, value);
    return schema != null
        ? AutomationGraphSchemaInput(
            key: ValueKey('${node.id}/${field.id}'),
            schema: schema,
            value: value,
            onChanged: changed,
            loader: resourceOptionsLoader,
          )
        : GraphValueInput(
            key: ValueKey('${node.id}/${field.id}'),
            field: field,
            value: value,
            onChanged: changed,
          );
  }

  void _removeParameter(AutomationSubgraph signature, String id, bool output) =>
      editor.updateSubgraph(
        signature.copyWith(
          parameters: output
              ? signature.parameters
              : signature.parameters.where((parameter) => parameter.id != id),
          outputs: output
              ? signature.outputs.where((parameter) => parameter.id != id)
              : signature.outputs,
        ),
      );
  Future<void> _addParameter(
    BuildContext context,
    AutomationSubgraph signature,
    bool output, {
    AutomationParameter? original,
  }) async {
    final parameter = await showDialog<AutomationParameter>(
      context: context,
      builder: (context) => AutomationParameterDialog(
        original: original,
        existingNames: {
          for (final port in output ? signature.outputs : signature.parameters)
            if (port.id != original?.id) port.name,
        },
      ),
    );
    if (parameter == null || !context.mounted) return;
    final current = editor.document.subgraphs[signature.id];
    if (current == null ||
        DocumentRevision.of(current.toJson()) !=
            DocumentRevision.of(signature.toJson())) {
      onError(StateError('Subgraph changed while editing its parameter.'));
      return;
    }
    try {
      editor.updateSubgraph(
        signature.copyWith(
          parameters: output
              ? signature.parameters
              : [
                  ...signature.parameters.where(
                    (port) => port.id != parameter.id,
                  ),
                  parameter,
                ],
          outputs: output
              ? [
                  ...signature.outputs.where((port) => port.id != parameter.id),
                  parameter,
                ]
              : signature.outputs,
        ),
      );
    } catch (error) {
      onError(error);
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.eyebrow,
    required this.title,
    required this.color,
    required this.onClose,
  });
  final String eyebrow;
  final String title;
  final Color color;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              eyebrow.toUpperCase(),
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      IconButton(
        tooltip: 'Close inspector',
        onPressed: onClose,
        icon: const Icon(Icons.close, size: 17),
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        padding: EdgeInsets.zero,
      ),
    ],
  );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.title,
    required this.onTap,
    this.subtitle,
    this.maxLines = 1,
    this.selected = false,
  });
  final String title;
  final String? subtitle;
  final int maxLines;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? ShowRunnerColors.accentSoft : Colors.transparent,
    borderRadius: BorderRadius.circular(4),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
            if (subtitle case final subtitle?)
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ShowRunnerColors.textMuted,
                  fontSize: 12,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: name,
    child: Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(
            color: selected ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onTap,
          child: SizedBox.square(
            dimension: 26,
            child: selected
                ? const Icon(Icons.check, size: 16, color: Color(0xff14161c))
                : null,
          ),
        ),
      ),
    ),
  );
}
