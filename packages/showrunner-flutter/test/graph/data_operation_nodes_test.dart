import 'package:flutter_test/flutter_test.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'package:showrunner_flutter/graph/controller/automation_editor_controller.dart';
import 'package:showrunner_flutter/graph/definitions/showrunner_graph_types.dart';
import 'package:showrunner_flutter/graph/definitions/showrunner_node_catalog.dart';
import 'package:showrunner_flutter/graph/domain/automation_document.dart';
import 'package:showrunner_flutter/plugins/registry/default_plugin_registrar.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';

void main() {
  late DartPluginRegistry registry;
  late AutomationEditorController editor;
  final math = actionNodeType('ShowRunner', 'math');
  setUp(() {
    registry = buildDefaultPluginRegistry();
    editor = AutomationEditorController(
      document: AutomationDocument.empty(id: 'd'),
      registry: registry,
    );
  });
  tearDown(() async {
    editor.dispose();
    await registry.close();
  });

  String add(String type, [String? operation]) {
    final id = editor.addNode(type, GraphPoint.zero);
    if (operation != null) {
      final data = editor.graph.activeSpace!.nodes[id]!.data;
      editor.graph.execute(
        UpdateNodeDataCommand(mainAutomationSpace, id, {
          ...data,
          'config': {...data['config'] as Map, 'operation': operation},
        }),
      );
    }
    return id;
  }

  Set<String> ports(String id) => {
    for (final port
        in editor.graph.resolution.structures[mainAutomationSpace]![id]!.ports)
      if (port.kind == GraphPortKind.data) port.id,
  };

  void connect(String from, String fromPort, String to, String toPort) =>
      editor.graph.execute(
        AddConnectionCommand(
          mainAutomationSpace,
          GraphConnection(
            id: newGraphId(),
            kind: GraphConnectionKind.data,
            from: PortRef(nodeId: from, portId: fromPort),
            to: PortRef(nodeId: to, portId: toPort),
          ),
        ),
      );

  test('an operation shows only what it uses and keeps connected ports', () {
    final sum = add(math, 'add'), result = add(math, 'add');
    expect(ports(sum), {'config:a', 'config:b', 'result:value'});
    connect(sum, 'result:value', result, 'config:b');
    final data = editor.graph.activeSpace!.nodes[result]!.data;
    editor.graph.execute(
      UpdateNodeDataCommand(mainAutomationSpace, result, {
        ...data,
        'config': {...data['config'] as Map, 'operation': 'abs'},
      }),
    );
    expect(ports(result), {'config:a', 'config:b', 'result:value'});
    expect(editor.graph.resolution.diagnostics, isEmpty);
    expect(ports(add(math, 'abs')), {'config:a', 'result:value'});
  });

  test('variable values feed typed inputs', () {
    final variable = add(actionNodeType('variables', 'getVariable'));
    connect(variable, 'result:value', add(math, 'add'), 'config:a');
    expect(editor.graph.resolution.diagnostics, isEmpty);
  });

  test('every operation offered by an action has its own node', () {
    for (final id in ['math', 'stringOp', 'listOp']) {
      final action = registry
          .findPlugin('ShowRunner')!
          .actions
          .singleWhere((action) => action.actionId.value == id);
      final options = action.configSchema!.fields
          .singleWhere((field) => field.key == 'operation')
          .options;
      expect(
        dataOperationsOf(actionNodeType('ShowRunner', id))!.keys,
        unorderedEquals(options),
      );
    }
  });

  test('integrations are not filed under built-in nodes', () {
    AutomationNodeCategory? of(String plugin, String action) =>
        AutomationNodeCategory.of(actionNodeType(plugin, action));
    expect(of('ShowRunner', 'math'), AutomationNodeCategory.math);
    expect(
      of('ShowRunner', 'convertNumberToString'),
      AutomationNodeCategory.conversion,
    );
    expect(of('variables', 'setVariable'), AutomationNodeCategory.variables);
    expect(of('obs', 'setScene'), isNull);
    expect(AutomationNodeCategory.of('unknown'), isNull);
  });
}
