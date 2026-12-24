import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/graph/runtime/graph_execution_engine.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/runtime/expression.dart';
import 'package:showrunner_flutter/schema/data_input.dart';
import '../support/graph_fixtures.dart';

const _text = DartDataInputSchema(
  label: 'Config',
  kind: DartDataInputKind.object,
  fields: [
    DartDataInputSchema(
      key: 'value',
      label: 'Value',
      kind: DartDataInputKind.text,
    ),
    DartDataInputSchema(
      key: 'note',
      label: 'Note',
      kind: DartDataInputKind.text,
    ),
  ],
);

void main() {
  for (final (name, engine) in [
    ('compiled', CompiledExecutionEngine() as GraphExecutionEngine),
    ('interpreter', const InterpreterExecutionEngine()),
  ]) {
    test('$name: templates in a connected value stay plain text', () async {
      final received = <RuntimeMap>[];
      final registry = DartPluginRegistry()
        ..register(
          DartPluginManifest(
            id: PluginId('test'),
            name: 'Test',
            actions: [
              ActionSpec<RuntimeMap, Object?>(
                pluginId: PluginId('test'),
                actionId: ActionId('message'),
                resultSchema: _text,
                invoke: (_, context) async => {
                  'value': context.contextState['message'],
                },
              ),
              ActionSpec<RuntimeMap, Object?>(
                pluginId: PluginId('test'),
                actionId: ActionId('send'),
                configSchema: _text,
                invoke: (config, _) async {
                  received.add(config);
                  return null;
                },
              ),
            ],
          ),
        );
      addTearDown(registry.close);
      const attack = '{{ variables }} {{ secret }}';
      await engine.executeWithRegistry(
        automation: automationFixture(
          nodes: [
            actionFixture('source', action: 'message'),
            actionFixture(
              'send',
              action: 'send',
              config: {'value': '', 'note': '{{ count }}: {{ message }}'},
            ),
          ],
          connections: [
            controlFixture('next', 'source', 'send'),
            valueFixture(
              'value',
              'source',
              'result:value',
              'send',
              'config:value',
            ),
          ],
          entryNodeId: 'source',
        ),
        registry: registry,
        context: EvaluationContext(
          contextState: {
            'message': attack,
            'count': 5.0,
            'secret': 'password',
            'variables': {'token': 'password'},
          },
        ),
      );
      expect(received.single['value'], attack);
      expect(received.single['note'], '5: $attack');
    });
  }
}
