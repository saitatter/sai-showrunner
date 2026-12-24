import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart' show GraphNode;
import 'model.dart';
import 'shader_node_definitions.dart';

class ShaderFindDialog extends StatefulWidget {
  const ShaderFindDialog({super.key, required this.document});
  final ShaderDocument document;
  @override
  State<ShaderFindDialog> createState() => _ShaderFindDialogState();
}

class _ShaderFindDialogState extends State<ShaderFindDialog> {
  String query = '';

  /// The title given by the author, or the name of what the node does.
  String _title(GraphNode node) =>
      switch (widget.document.space.nodePresentations[node.id]?.title) {
        final title? when title.isNotEmpty => title,
        _ => _definition(node)?.name ?? 'Unknown node',
      };

  String _type(GraphNode node) => switch (_definition(node)) {
    final definition? when definition.name != _title(node) =>
      '${definition.name} · ${definition.category}',
    final definition => definition?.category ?? 'Unknown',
  };

  ShaderNodeDefinition? _definition(GraphNode node) =>
      shaderNodeDefinitionById[node.shaderDefinitionId];

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Find in shader graph'),
    content: SizedBox(
      width: 520,
      height: 420,
      child: Column(
        children: [
          TextField(
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Search graph nodes'),
            onChanged: (value) => setState(() => query = value),
          ),
          Expanded(
            child: ListView(
              children: [
                for (final node in widget.document.nodes)
                  if ('${_title(node)} ${_type(node)}'.toLowerCase().contains(
                    query.toLowerCase(),
                  ))
                    ListTile(
                      dense: true,
                      title: Text(_title(node)),
                      subtitle: Text(_type(node)),
                      onTap: () => Navigator.pop(context, node.id),
                    ),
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
}
