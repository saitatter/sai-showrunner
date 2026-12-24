import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../controller/automation_editor_controller.dart';
import '../definitions/showrunner_node_catalog.dart';
import '../domain/automation_document.dart';
import 'automation_node_style.dart';

/// Names shown to authors in place of node types, node ids and space ids.
extension AutomationNodeLabels on AutomationEditorController {
  /// The title given by the author, or the name of what the node does.
  String nodeTitle(GraphSpace space, GraphNode node) =>
      switch (space.nodePresentations[node.id]?.title) {
        final title? when title.isNotEmpty => title,
        _ => nodeTypeName(space, node),
      };

  String nodeTypeName(GraphSpace space, GraphNode node) =>
      definitions.definitions[node.type]?.label(
        NodeDefinitionContext(
          document: graph.document,
          space: space,
          node: node,
        ),
      ) ??
      'Unknown node';

  /// Where a node comes from and what it is, such as `YouTube · Trigger`.
  String nodeOrigin(String type) {
    final group = AutomationNodeGroup.of(type);
    final plugin = automationNodePlugin(type);
    final owner =
        AutomationNodeCategory.of(type)?.label ??
        (plugin == null
            ? null
            : definitions.plugins.findPlugin(plugin)?.name ?? plugin);
    return owner == null || group == AutomationNodeGroup.flow
        ? owner ?? group.label
        : '$owner · ${group.label}';
  }

  String spaceName(String spaceId) => spaceId == mainAutomationSpace
      ? 'Main graph'
      : document.subgraphs.values
                .where((signature) => signature.spaceId == spaceId)
                .firstOrNull
                ?.name ??
            'Subgraph';
}
