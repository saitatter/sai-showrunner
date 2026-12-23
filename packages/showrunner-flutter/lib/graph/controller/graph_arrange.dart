import 'dart:math' as math;
import 'package:sai_nodes_core/sai_nodes_core.dart';

enum GraphArrangement { tidy, alignTops, alignLefts, distribute }

/// Computes new top-left positions; the caller applies them as one command.
Map<String, GraphPoint> arrangeGraph(
  GraphArrangement arrangement,
  GraphSpace space,
  Map<String, GraphRect> bounds,
) {
  if (bounds.isEmpty) return const {};
  final ids = bounds.keys.toList();
  switch (arrangement) {
    case GraphArrangement.tidy:
      return _tidy(space, bounds);
    case GraphArrangement.alignTops:
      final top = bounds.values.map((rect) => rect.top).reduce(math.min);
      return {for (final id in ids) id: GraphPoint(bounds[id]!.left, top)};
    case GraphArrangement.alignLefts:
      final left = bounds.values.map((rect) => rect.left).reduce(math.min);
      return {for (final id in ids) id: GraphPoint(left, bounds[id]!.top)};
    case GraphArrangement.distribute:
      if (ids.length < 3) return const {};
      ids.sort((a, b) => bounds[a]!.left.compareTo(bounds[b]!.left));
      final start = bounds[ids.first]!.left;
      final end = bounds[ids.last]!.right;
      final widths = ids.fold(0.0, (sum, id) => sum + bounds[id]!.width);
      // Never pull nodes on top of each other when the span is too short.
      final gap = math.max(24.0, (end - start - widths) / (ids.length - 1));
      var x = start;
      return {
        for (final id in ids)
          id: () {
            final point = GraphPoint(x, bounds[id]!.top);
            x += bounds[id]!.width + gap;
            return point;
          }(),
      };
  }
}

/// Places nodes left to right by connection depth. Separate flows are stacked,
/// and loops keep the first node reached as the start of the cycle.
Map<String, GraphPoint> _tidy(GraphSpace space, Map<String, GraphRect> bounds) {
  const columnGap = 90.0, rowGap = 40.0;
  final outgoing = <String, Set<String>>{for (final id in bounds.keys) id: {}};
  final incoming = <String, Set<String>>{for (final id in bounds.keys) id: {}};
  for (final edge in space.connections.values) {
    final from = edge.from.nodeId, to = edge.to.nodeId;
    if (from == to || !bounds.containsKey(from) || !bounds.containsKey(to)) {
      continue;
    }
    outgoing[from]!.add(to);
    incoming[to]!.add(from);
  }

  final left = bounds.values.map((rect) => rect.left).reduce(math.min);
  var top = bounds.values.map((rect) => rect.top).reduce(math.min);
  final result = <String, GraphPoint>{};
  final visited = <String>{};
  for (final seed in bounds.keys) {
    if (!visited.add(seed)) continue;
    final flow = [seed];
    for (var i = 0; i < flow.length; i++) {
      for (final next in {...outgoing[flow[i]]!, ...incoming[flow[i]]!}) {
        if (visited.add(next)) flow.add(next);
      }
    }

    final order = bounds.keys.where(flow.toSet().contains).toList();
    final waiting = {for (final id in order) id: incoming[id]!.length};
    final depth = {for (final id in order) id: 0};
    final columns = <List<String>>[];
    final predecessors = {for (final id in order) id: <String>{}};
    while (waiting.isNotEmpty) {
      final ready = [
        for (final id in waiting.keys)
          if (waiting[id] == 0) id,
      ];
      if (ready.isEmpty) ready.add(waiting.keys.first);
      for (final id in ready) {
        waiting.remove(id);
      }
      for (final id in ready) {
        while (columns.length <= depth[id]!) {
          columns.add([]);
        }
        columns[depth[id]!].add(id);
        for (final next in outgoing[id]!) {
          if (!waiting.containsKey(next)) continue;
          waiting[next] = waiting[next]! - 1;
          depth[next] = math.max(depth[next]!, depth[id]! + 1);
          predecessors[next]!.add(id);
        }
      }
    }

    var x = left, bottom = top;
    for (final column in columns) {
      if (column.isEmpty) continue;
      double wanted(String id) => predecessors[id]!.isEmpty
          ? top
          : predecessors[id]!.map((from) => result[from]!.y).reduce(math.min);
      final targets = {for (final id in column) id: wanted(id)};
      column.sort((a, b) {
        final byTarget = targets[a]!.compareTo(targets[b]!);
        return byTarget != 0
            ? byTarget
            : bounds[a]!.top.compareTo(bounds[b]!.top);
      });
      var y = top;
      var width = 0.0;
      for (final id in column) {
        y = math.max(y, targets[id]!);
        result[id] = GraphPoint(x, y);
        y += bounds[id]!.height + rowGap;
        width = math.max(width, bounds[id]!.width);
      }
      bottom = math.max(bottom, y);
      x += width + columnGap;
    }
    top = bottom + rowGap;
  }
  return result;
}
