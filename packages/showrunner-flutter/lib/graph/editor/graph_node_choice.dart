import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';

/// What a node does within its category, such as trigger or action.
abstract interface class GraphNodeKind {
  /// Position among the kinds of one category.
  int get index;
  String get label;
  String get pluralLabel;
  Color get color;
}

/// Heading above related categories.
final class GraphNodeSection {
  const GraphNodeSection(this.label, this.color, {this.order = 0});
  final String label;
  final Color color;
  final int order;
}

/// Expandable list of nodes. Categories with the same [key] are one category.
final class GraphNodeCategory {
  const GraphNodeCategory({
    required this.key,
    required this.label,
    required this.icon,
    this.section,
    this.order = 0,
    this.splitKinds = false,
  });
  final String key;
  final String label;
  final Widget Function(double size) icon;
  final GraphNodeSection? section;

  /// Position in its section; categories of equal order keep the given order.
  final int order;

  /// Lists each kind of node under its own heading.
  final bool splitKinds;
}

/// One entry of the node list. [create] returns the node to add to the graph.
final class GraphNodeChoice {
  const GraphNodeChoice({
    required this.key,
    required this.label,
    required this.category,
    required this.icon,
    required this.color,
    required this.create,
    this.kind,
    this.keywords = '',
  });
  final String key;
  final String label;
  final GraphNodeCategory category;

  /// Small icon used below the category, which already shows its own.
  final IconData icon;
  final Color color;
  final GraphNode Function() create;
  final GraphNodeKind? kind;

  /// Extra text that search matches but does not show.
  final String keywords;
}

final class GraphNodeFilter {
  const GraphNodeFilter(this.label, this.color, this.matches);
  final String label;
  final Color color;
  final bool Function(GraphNodeChoice choice) matches;
}
