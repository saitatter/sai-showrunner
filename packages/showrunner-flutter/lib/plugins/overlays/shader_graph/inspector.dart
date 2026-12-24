import 'package:material_ui/material_ui.dart';
import '../../../design_system/controls/controls.dart';
import '../../../graph/editor/graph_inspector.dart';
import '../../../graph/editor/graph_inspector_card.dart';
import '../../../graph/editor/graph_workspace_commands.dart';
import 'model.dart';
import 'shader_graph_adapter.dart';

/// What the shared inspector shows for shaders.
class ShaderGraphInspector extends StatelessWidget {
  const ShaderGraphInspector({
    super.key,
    required this.adapter,
    required this.workspace,
    required this.onClose,
    required this.onValidityChanged,
  });
  final ShaderGraphAdapter adapter;
  final GraphWorkspaceCommands workspace;
  final VoidCallback onClose;
  final void Function(String nodeId, String fieldId, bool valid)
  onValidityChanged;

  static const _outputDefinition = 'fragment_output';

  @override
  Widget build(BuildContext context) => GraphInspector(
    adapter: adapter,
    workspace: workspace,
    onClose: onClose,
    documentLabel: 'Shader',
    documentCards: [_outputCard()],
    nodeCards: (space, node) => [
      GraphNodeDetailsCard(
        adapter: adapter,
        space: space,
        node: node,
        facts: [('Category', adapter.nodeOrigin(node.type))],
        actions: [
          if (node.shaderDefinitionId == _outputDefinition)
            GraphInspectorButton(
              label: 'Use as shader output',
              icon: Icons.flag_outlined,
              onPressed: adapter.editor.document.outputNodeId == node.id
                  ? null
                  : () => adapter.editor.setOutput(node.id),
            ),
        ],
      ),
      GraphNodeSettingsCard(
        adapter: adapter,
        space: space,
        node: node,
        onValidityChanged: (field, valid) =>
            onValidityChanged(node.id, field.id, valid),
      ),
    ],
  );

  Widget _outputCard() {
    final document = adapter.editor.document;
    final outputs = [
      for (final node in document.nodes)
        if (node.shaderDefinitionId == _outputDefinition) node,
    ];
    return GraphInspectorCard(
      title: 'Output',
      icon: Icons.output,
      children: [
        SrDropdown<String>(
          isExpanded: true,
          value: outputs.any((node) => node.id == document.outputNodeId)
              ? document.outputNodeId
              : null,
          hint: const Text('Select fragment output'),
          items: [
            for (final node in outputs)
              DropdownMenuItem(
                value: node.id,
                child: Text(
                  adapter.nodeTitle(document.space, node),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: adapter.editor.setOutput,
        ),
      ],
    );
  }
}
