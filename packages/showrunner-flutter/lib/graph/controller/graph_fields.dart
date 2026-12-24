import 'package:sai_nodes_core/sai_nodes_core.dart';

/// The value of [field] stored in [node], or the default its definition gives.
Object? graphFieldValue(GraphNode node, ResolvedField field) {
  Object? value = node.data;
  for (final key in field.dataPath) {
    if (value is! Map || !value.containsKey(key)) {
      return field.metadata['defaultValue'];
    }
    value = value[key];
  }
  return value;
}

extension GraphFields on GraphController {
  /// Replaces one field of a node; edits of the same field share an undo step.
  void updateNodeField(String nodeId, ResolvedField field, Object? value) {
    final spaceId = activeSpaceId!;
    GraphJson replace(GraphJson source, int depth) {
      final key = field.dataPath[depth];
      if (depth == field.dataPath.length - 1) return {...source, key: value};
      final child = source[key];
      return {
        ...source,
        key: replace(
          child is Map ? Map<String, Object?>.from(child) : {},
          depth + 1,
        ),
      };
    }

    execute(
      UpdateNodeDataCommand(
        spaceId,
        nodeId,
        replace(activeSpace!.nodes[nodeId]!.data, 0),
      ),
      label: 'Edit ${field.label}',
      coalesceKey: (spaceId, nodeId, field.id),
    );
  }
}
