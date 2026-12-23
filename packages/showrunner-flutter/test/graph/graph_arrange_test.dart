import 'package:flutter_test/flutter_test.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'package:showrunner_flutter/graph/controller/automation_editor_controller.dart';
import 'package:showrunner_flutter/graph/controller/graph_arrange.dart';
import 'package:showrunner_flutter/graph/domain/automation_document.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';

void main() {
  late DartPluginRegistry registry;
  late AutomationEditorController editor;
  setUp(() {
    registry = DartPluginRegistry();
    editor = AutomationEditorController(
      document: AutomationDocument.empty(id: 'd'),
      registry: registry,
    );
  });
  tearDown(() async {
    editor.dispose();
    await registry.close();
  });

  Map<String, GraphPoint> tidy(Map<String, GraphRect> bounds) =>
      arrangeGraph(GraphArrangement.tidy, editor.graph.activeSpace!, bounds);
  GraphRect at(double x, double y) => GraphRect(x, y, x + 200, y + 100);
  void connect(String from, String to) => editor.graph.execute(
    AddConnectionCommand(
      editor.graph.activeSpaceId!,
      GraphConnection(
        id: '$from-$to',
        from: PortRef(nodeId: from, portId: 'flow:next'),
        to: PortRef(nodeId: to, portId: 'exec.in'),
        kind: GraphConnectionKind.control,
      ),
    ),
  );

  test('tidy orders connected nodes and stacks separate flows', () {
    final first = editor.addNode('showrunner.if', GraphPoint.zero);
    final second = editor.addNode('showrunner.if', GraphPoint.zero);
    final alone = editor.addNode('showrunner.if', GraphPoint.zero);
    connect(first, second);
    final result = tidy({
      second: at(0, 0),
      first: at(500, 40),
      alone: at(20, 20),
    });
    expect(result[first]!.x, 0);
    expect(result[second]!.x, greaterThan(200));
    expect(result[second]!.y, result[first]!.y);
    expect(result[alone]!.y, greaterThan(result[first]!.y + 100));
  });

  test('tidy terminates for cycles and places every node', () {
    final first = editor.addNode('showrunner.if', GraphPoint.zero);
    final second = editor.addNode('showrunner.if', GraphPoint.zero);
    connect(first, second);
    connect(second, first);
    final result = tidy({first: at(0, 0), second: at(0, 0)});
    expect(result.keys, {first, second});
    expect(result[first], isNot(result[second]));
  });

  test('aligns and distributes without overlapping', () {
    final bounds = {'a': at(0, 30), 'b': at(50, 10), 'c': at(120, 50)};
    final space = editor.graph.activeSpace!;
    final tops = arrangeGraph(GraphArrangement.alignTops, space, bounds);
    expect({for (final point in tops.values) point.y}, {10});
    final lefts = arrangeGraph(GraphArrangement.alignLefts, space, bounds);
    expect({for (final point in lefts.values) point.x}, {0});
    final spread = arrangeGraph(GraphArrangement.distribute, space, bounds);
    expect(spread['b']!.x, greaterThanOrEqualTo(200));
    expect(spread['c']!.x, greaterThanOrEqualTo(spread['b']!.x + 200));
    expect(arrangeGraph(GraphArrangement.tidy, space, {}), isEmpty);
  });
}
