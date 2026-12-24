import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/graph/definitions/showrunner_graph_types.dart';
import 'package:showrunner_flutter/graph/definitions/showrunner_node_catalog.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_bootstrap.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';

void main() {
  test('actions and triggers have readable names, unique within a plugin', () {
    final hub = DartPluginEventHub();
    addTearDown(hub.dispose);
    final registry = createDefaultPluginRegistry(eventHub: hub);
    addTearDown(registry.close);
    final types = <String>{};
    final problems = <String>[];
    for (final plugin in registry.plugins) {
      final names = <String, String>{};
      void check(String type, String id, String? name) {
        types.add(type);
        if (name == null || name == id || !RegExp(r'^[A-Z]').hasMatch(name)) {
          problems.add('$type is shown as "$name"');
        } else if (!hiddenNodeTypes.contains(type)) {
          final other = names[name];
          if (other != null) problems.add('$type and $other: "$name"');
          names[name] = type;
        }
      }

      for (final action in plugin.actions) {
        final id = action.actionId.value;
        check(actionNodeType(plugin.id.value, id), id, action.displayName);
      }
      for (final trigger in plugin.triggers) {
        final id = trigger.triggerId.value;
        check(triggerNodeType(plugin.id.value, id), id, trigger.displayName);
      }
    }
    expect(problems, isEmpty);
    expect(types, containsAll(hiddenNodeTypes));
  });
}
