import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../controller/graph_fields.dart';
import 'graph_editor_style.dart';
import 'graph_node_choice.dart';

/// What one kind of graph adds to the shared editor: the names, icons and
/// nodes authors see. Everything else in the editor is common to all graphs.
abstract class GraphEditorAdapter {
  const GraphEditorAdapter();

  GraphController get graph;

  /// Identity of the open document. Dialogs opened for another session must
  /// not change the document that replaced it.
  Object get session;

  /// Problems shown in the status line, the banner and the inspector.
  List<GraphDiagnostic> get issues => graph.resolution.diagnostics;

  /// Every node that can be added now, in the order equal matches are listed.
  List<GraphNodeChoice> nodeChoices();
  List<GraphNodeFilter> get nodeFilters => const [];
  String get nodeSearchHint => 'Search nodes';

  Color nodeColor(String type);

  /// Icon tile of a node, tinted with [color] or the node's own color.
  Widget nodeIcon(String type, {Color? color, double size = 24});

  /// Where a node comes from and what it is, such as `YouTube · Trigger`.
  String nodeOrigin(String type);

  /// One word for what the inspector is showing.
  String nodeKind(String type) => 'Node';

  String spaceName(String spaceId) => 'Main graph';
  Color portColor(ResolvedPort port) => graphPortColor(port);

  /// The title given by the author, or the name of what the node does.
  String nodeTitle(GraphSpace space, GraphNode node) =>
      switch (space.nodePresentations[node.id]?.title) {
        final title? when title.isNotEmpty => title,
        _ => nodeTypeName(space, node),
      };

  String nodeTypeName(GraphSpace space, GraphNode node) =>
      graph.resolver.definitions[node.type]?.label(
        NodeDefinitionContext(
          document: graph.document,
          space: space,
          node: node,
        ),
      ) ??
      'Unknown node';

  void updateField(String nodeId, ResolvedField field, Object? value) =>
      graph.updateNodeField(nodeId, field, value);
}
