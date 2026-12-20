import 'package:flutter/material.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../controller/automation_editor_controller.dart';
import '../domain/automation_document.dart';

enum _NodeKindFilter { all, triggers, actions, flow }

class AutomationNodePicker extends StatefulWidget {
  const AutomationNodePicker({super.key, required this.editor});
  final AutomationEditorController editor;
  @override
  State<AutomationNodePicker> createState() => _AutomationNodePickerState();
}

class _AutomationNodePickerState extends State<AutomationNodePicker> {
  String search = '';
  _NodeKindFilter filter = _NodeKindFilter.all;

  @override
  Widget build(BuildContext context) {
    final editor = widget.editor;
    final allChoices =
        <
          ({
            String type,
            String label,
            String category,
            _NodeKindFilter kind,
            GraphJson data,
          })
        >[
          for (final definition
              in editor.definitions.definitions.definitions.values)
            if (!{
              'showrunner.parameter',
              'showrunner.subgraphCall',
            }.contains(definition.type))
              (
                type: definition.type,
                label: _definitionLabel(editor, definition),
                category:
                    definition
                        .style(
                          NodeVisualContext(
                            document: editor.graph.document,
                            space: editor.graph.activeSpace!,
                            node: GraphNode(
                              id: 'palette',
                              type: definition.type,
                              data: editor.definitions.defaultData(
                                definition.type,
                              ),
                            ),
                          ),
                        )
                        .category ??
                    'General',
                kind: _kindForType(definition.type),
                data: editor.definitions.defaultData(definition.type),
              ),
          for (final signature in editor.document.subgraphs.values)
            (
              type: 'showrunner.subgraphCall',
              label: 'Call ${signature.name}',
              category: 'Subgraphs',
              kind: _NodeKindFilter.flow,
              data: {'subgraphId': signature.id, 'arguments': {}},
            ),
          for (final parameter
              in editor.activeSubgraph?.parameters ?? <AutomationParameter>[])
            (
              type: 'showrunner.parameter',
              label: 'Parameter: ${parameter.name}',
              category: 'Parameters',
              kind: _NodeKindFilter.flow,
              data: {'parameterId': parameter.id},
            ),
        ];

    final query = search.trim().toLowerCase();
    final filtered =
        allChoices.where((choice) {
          if (filter != _NodeKindFilter.all && choice.kind != filter) {
            return false;
          }
          if (query.isEmpty) return true;
          return '${choice.label} ${choice.category} ${choice.type}'
              .toLowerCase()
              .contains(query);
        }).toList()..sort((a, b) {
          final cat = a.category.compareTo(b.category);
          return cat != 0 ? cat : a.label.compareTo(b.label);
        });

    final rows = <Object>[];
    String? lastCategory;
    for (final choice in filtered) {
      if (choice.category != lastCategory) {
        lastCategory = choice.category;
        rows.add(choice.category);
      }
      rows.add(choice);
    }

    return AlertDialog(
      title: const Text('Add node'),
      content: SizedBox(
        width: 560,
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Search nodes'),
              onChanged: (value) => setState(() => search = value),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: [
                for (final entry in const [
                  (_NodeKindFilter.all, 'All'),
                  (_NodeKindFilter.triggers, 'Triggers'),
                  (_NodeKindFilter.actions, 'Actions'),
                  (_NodeKindFilter.flow, 'Flow'),
                ])
                  ChoiceChip(
                    label: Text(entry.$2),
                    selected: filter == entry.$1,
                    onSelected: (_) => setState(() => filter = entry.$1),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: rows.isEmpty
                  ? const Center(child: Text('No matching nodes'))
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        if (row is String) {
                          return Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                            child: Text(
                              row,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          );
                        }
                        final choice =
                            row
                                as ({
                                  String type,
                                  String label,
                                  String category,
                                  _NodeKindFilter kind,
                                  GraphJson data,
                                });
                        return ListTile(
                          dense: true,
                          title: Text(choice.label),
                          subtitle: Text(choice.category),
                          onTap: () => Navigator.of(context).pop(
                            GraphNode(
                              id: newGraphId(),
                              type: choice.type,
                              data: choice.data,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

_NodeKindFilter _kindForType(String type) {
  if (type.startsWith('trigger.') || type == 'trigger') {
    return _NodeKindFilter.triggers;
  }
  if (type.startsWith('action.') || type == 'action') {
    return _NodeKindFilter.actions;
  }
  return _NodeKindFilter.flow;
}

String _definitionLabel(
  AutomationEditorController editor,
  NodeDefinition definition,
) => definition.label(
  NodeDefinitionContext(
    document: editor.graph.document,
    space: editor.graph.activeSpace!,
    node: GraphNode(
      id: 'palette',
      type: definition.type,
      data: editor.definitions.defaultData(definition.type),
    ),
  ),
);
