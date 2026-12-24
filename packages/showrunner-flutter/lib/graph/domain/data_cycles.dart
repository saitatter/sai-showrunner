import 'package:sai_nodes_core/sai_nodes_core.dart';

const _loopNodeTypes = {
  'showrunner.for',
  'showrunner.forEach',
  'showrunner.while',
};

final _cycles = Expando<List<List<String>>>();

/// Groups of nodes that wait for each other's values although each runs only
/// once, so the value is always empty. Inside a loop such a connection carries
/// the value of the previous round, which is a valid way to build a total.
List<List<String>> emptyDataCycles(GraphSpace space) =>
    _cycles[space] ??= _findCycles(space);

List<List<String>> _findCycles(GraphSpace space) {
  final values = <String, Set<String>>{};
  final steps = <String, Set<String>>{};
  final repeated = <String>{};
  for (final edge in space.connections.values) {
    if (edge.kind == GraphConnectionKind.data) {
      (values[edge.from.nodeId] ??= {}).add(edge.to.nodeId);
      continue;
    }
    (steps[edge.from.nodeId] ??= {}).add(edge.to.nodeId);
    if (edge.from.portId == 'flow:body' &&
        _loopNodeTypes.contains(space.nodes[edge.from.nodeId]?.type)) {
      repeated.add(edge.to.nodeId);
    }
  }
  repeated.addAll(_reachable(steps, repeated));
  final cycles = <List<String>>[];
  final grouped = <String>{};
  final reach = <String, Set<String>>{};
  Set<String> after(String id) => reach[id] ??= _reachable(values, {id});
  for (final id in values.keys) {
    if (grouped.contains(id) || !after(id).contains(id)) continue;
    final cycle = [
      for (final other in after(id))
        if (after(other).contains(id)) other,
    ];
    grouped.addAll(cycle);
    if (!cycle.any(repeated.contains)) cycles.add(cycle);
  }
  return cycles;
}

/// Nodes behind [starts], which include a start only when a path returns to it.
Set<String> _reachable(Map<String, Set<String>> edges, Set<String> starts) {
  final found = <String>{};
  final open = [for (final id in starts) ...?edges[id]];
  while (open.isNotEmpty) {
    final id = open.removeLast();
    if (found.add(id)) open.addAll(edges[id] ?? const {});
  }
  return found;
}
