import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../components/data_inputs/resource_schema.dart';
import '../../design_system/tokens/tokens.dart';
import '../../persistence/document_revision.dart';
import '../../runtime/execution_trace.dart';
import '../controller/automation_editor_controller.dart';
import '../domain/automation_document.dart';
import '../editor/graph_inspector.dart';
import '../editor/graph_inspector_card.dart';
import '../editor/graph_value_input.dart';
import '../editor/graph_workspace_commands.dart';
import '../execution/showrunner_execution_visual_adapter.dart';
import 'automation_execution_path.dart';
import 'automation_graph_adapter.dart';
import 'automation_graph_schema_input.dart';
import 'automation_parameter_dialog.dart';

/// What the shared inspector shows for automations.
class AutomationGraphInspector extends StatelessWidget {
  const AutomationGraphInspector({
    super.key,
    required this.adapter,
    required this.workspace,
    required this.onClose,
    this.execution,
    this.resourceOptionsLoader,
    this.onRunNode,
  });
  final AutomationGraphAdapter adapter;
  final GraphWorkspaceCommands workspace;
  final VoidCallback onClose;
  final ShowrunnerExecutionVisualAdapter? execution;
  final ResourceOptionsLoader? resourceOptionsLoader;
  final Future<void> Function(String nodeId)? onRunNode;

  AutomationEditorController get editor => adapter.editor;
  GraphController get graph => editor.graph;

  @override
  Widget build(BuildContext context) {
    final signature = editor.activeSubgraph;
    return GraphInspector(
      adapter: adapter,
      workspace: workspace,
      onClose: onClose,
      documentLabel: signature == null ? 'Automation' : 'Subgraph',
      documentCards: [
        signature == null
            ? _automationCard()
            : _subgraphCard(context, signature),
      ],
      nodeCards: _nodeCards,
      trailingCards: [
        _subgraphsCard(),
        if (execution case final execution?)
          AutomationExecutionPath(
            execution: execution,
            labelOf: (step) {
              final space = graph.document.spaces[_spaceOf(step)];
              final node = space?.nodes[step.nodeId];
              return space == null || node == null
                  ? step.nodeId
                  : adapter.nodeTitle(space, node);
            },
            onSelect: (step) =>
                workspace.focusNode(_spaceOf(step), step.nodeId),
          ),
      ],
    );
  }

  static String _spaceOf(ExecutionNodeRef step) => switch (step.scope) {
    MainGraphScope() => mainAutomationSpace,
    SubgraphScope(:final id) => 'space:subgraph:$id',
  };

  List<Widget> _nodeCards(GraphSpace space, GraphNode node) => [
    GraphNodeDetailsCard(
      adapter: adapter,
      space: space,
      node: node,
      facts: [
        ('Source', adapter.nodeOwner(node.type) ?? 'Unknown'),
        ('ID', node.id),
      ],
      actions: [
        GraphInspectorButton(
          label: 'Set as entry node',
          icon: Icons.flag_outlined,
          onPressed: () {
            try {
              editor.setEntry(node.id);
            } catch (error) {
              workspace.showError(error);
            }
          },
        ),
        if (onRunNode != null)
          GraphInspectorButton(
            label: 'Run from this node',
            icon: Icons.play_arrow,
            onPressed: () => onRunNode!(node.id),
          ),
      ],
    ),
    GraphNodeSettingsCard(
      adapter: adapter,
      space: space,
      node: node,
      fieldBuilder: (field, value, onChanged) =>
          switch (editor.definitions.schemaForField(node.type, field)) {
            final schema? => AutomationGraphSchemaInput(
              key: ValueKey('${node.id}/${field.id}'),
              schema: schema,
              value: value,
              onChanged: onChanged,
              loader: resourceOptionsLoader,
            ),
            null => null,
          },
    ),
  ];

  Widget _automationCard() => GraphInspectorCard(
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
      GraphInspectorCard(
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
                    child: GraphInspectorLink(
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
              child: GraphInspectorButton(
                onPressed: () => _addParameter(context, signature, output),
                icon: Icons.add,
                label: output ? 'Add output' : 'Add parameter',
              ),
            ),
          ],
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: GraphInspectorButton(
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
    return GraphInspectorCard(
      key: const ValueKey('subgraphs'),
      title: 'Subgraphs',
      icon: Icons.account_tree_outlined,
      trailing: signatures.isEmpty ? null : '${signatures.length}',
      children: [
        for (final signature in signatures)
          GraphInspectorLink(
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
          GraphInspectorLink(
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
          child: GraphInspectorButton(
            label: 'Create subgraph',
            icon: Icons.add,
            onPressed: editor.createSubgraph,
          ),
        ),
      ],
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
      workspace.showError(
        StateError('Subgraph changed while editing its parameter.'),
      );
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
      workspace.showError(error);
    }
  }
}
