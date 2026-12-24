import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/graph/controller/automation_editor_controller.dart';
import 'package:showrunner_flutter/graph/domain/data_cycles.dart';
import 'package:showrunner_flutter/graph/ui/automation_graph_adapter.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/showrunner/manifest.dart';
import '../support/graph_fixtures.dart';

GraphNode _math(String id) =>
    actionFixture(id, plugin: 'ShowRunner', action: 'math');
GraphConnection _value(String from, String to) =>
    valueFixture('$from-$to', from, 'result:value', to, 'config:a');
GraphSpace _space(List<GraphNode> nodes, List<GraphConnection> connections) =>
    automationFixture(
      nodes: nodes,
      connections: connections,
    ).graph.spaces[mainAutomationSpace]!;

void main() {
  test('finds nodes that wait for their own or each other\'s result', () {
    final nodes = [_math('a'), _math('b'), _math('c')];
    expect(
      emptyDataCycles(_space(nodes, [_value('a', 'b'), _value('b', 'c')])),
      isEmpty,
    );
    expect(emptyDataCycles(_space(nodes, [_value('a', 'a')])), [
      ['a'],
    ]);
    final pair = emptyDataCycles(
      _space(nodes, [_value('a', 'b'), _value('b', 'a'), _value('b', 'c')]),
    );
    expect(pair.single, unorderedEquals(['a', 'b']));
  });

  test('a loop may use the result of its previous round', () {
    final nodes = [GraphNode(id: 'loop', type: 'showrunner.for'), _math('sum')];
    List<List<String>> cycles(String port) => emptyDataCycles(
      _space(nodes, [
        controlFixture('step', 'loop', 'sum', port: port),
        _value('sum', 'sum'),
      ]),
    );
    expect(cycles('flow:body'), isEmpty);
    expect(cycles('flow:next'), hasLength(1));
  });

  test('the editor names the nodes and still allows running', () async {
    final registry = DartPluginRegistry()..register(createShowRunnerPlugin());
    final editor = AutomationEditorController(
      document: automationFixture(
        nodes: [_math('a')],
        connections: [_value('a', 'a')],
        entryNodeId: 'a',
      ),
      registry: registry,
    );
    addTearDown(() async {
      editor.dispose();
      await registry.close();
    });
    expect(editor.graph.resolution.diagnostics, isEmpty);
    final issue = AutomationGraphAdapter(editor).issues.single;
    expect(issue.severity, GraphDiagnosticSeverity.warning);
    expect(issue.entityId, 'a');
    expect(issue.message, contains('uses its own result'));
  });
}
