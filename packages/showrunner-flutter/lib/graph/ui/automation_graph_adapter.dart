import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../design_system/tokens/tokens.dart';
import '../../features/plugins/plugin_icon_tile.dart';
import '../../plugins/registry/plugin_registry.dart';
import '../controller/automation_editor_controller.dart';
import '../definitions/node_catalog.dart';
import '../domain/automation_document.dart';
import '../domain/data_cycles.dart';
import '../editor/graph_editor_adapter.dart';
import '../editor/graph_node_choice.dart';
import 'automation_node_style.dart';

const _builtInSection = GraphNodeSection('Built-in', Color(0xff64b5f6));
const _pluginSection = GraphNodeSection('Plugins', Color(0xff9b7bff), order: 1);

final automationTriggerFilter = GraphNodeFilter(
  'Triggers',
  AutomationNodeGroup.trigger.color,
  (choice) => choice.kind == AutomationNodeGroup.trigger,
);

final _nodeFilters = [
  GraphNodeFilter('All', ShowRunnerColors.accentText, (_) => true),
  for (final section in [_builtInSection, _pluginSection])
    GraphNodeFilter(
      section.label,
      section.color,
      (choice) => choice.category.section == section,
    ),
  automationTriggerFilter,
];

/// Names, icons and nodes of automations in the shared graph editor.
final class AutomationGraphAdapter extends GraphEditorAdapter {
  const AutomationGraphAdapter(this.editor);
  final AutomationEditorController editor;

  @override
  GraphController get graph => editor.graph;
  @override
  Object get session => editor;

  @override
  List<GraphDiagnostic> get issues => [
    ...super.issues,
    for (final space in graph.document.spaces.values)
      for (final cycle in emptyDataCycles(space))
        GraphDiagnostic(
          code: 'data-cycle',
          message: _cycleMessage(space, cycle),
          severity: GraphDiagnosticSeverity.warning,
          kind: GraphEntityKind.node,
          entityId: cycle.first,
          spaceId: space.id,
        ),
  ];

  String _cycleMessage(GraphSpace space, List<String> cycle) {
    final names = [
      for (final id in cycle)
        if (space.nodes[id] case final node?) nodeTitle(space, node),
    ];
    return cycle.length == 1
        ? '${names.join()} uses its own result, which is still empty when it '
              'runs. Remove that connection.'
        : '${names.join(', ')} wait for each other\'s results, which are '
              'still empty when they run. Remove one of the connections.';
  }

  @override
  String get nodeSearchHint => 'Search nodes and plugins';
  @override
  List<GraphNodeFilter> get nodeFilters => _nodeFilters;

  @override
  Color nodeColor(String type) => AutomationNodeGroup.of(type).color;

  @override
  Widget nodeIcon(String type, {Color? color, double size = 24}) =>
      automationNodeIcon(type, color: color ?? nodeColor(type), size: size);

  @override
  String nodeKind(String type) => switch (AutomationNodeGroup.of(type)) {
    AutomationNodeGroup.flow => 'Node',
    final group => group.label,
  };

  @override
  String nodeOrigin(String type) {
    final group = AutomationNodeGroup.of(type);
    final owner = nodeOwner(type);
    return owner == null || group == AutomationNodeGroup.flow
        ? owner ?? group.label
        : '$owner · ${group.label}';
  }

  /// The built-in category or the integration a node belongs to.
  String? nodeOwner(String type) =>
      AutomationNodeCategory.of(type)?.label ??
      switch (automationNodePlugin(type)) {
        final plugin? => _pluginName(plugin),
        null => null,
      };

  String _pluginName(String id) =>
      editor.definitions.plugins.findPlugin(id)?.name ?? id;

  @override
  String spaceName(String spaceId) => spaceId == mainAutomationSpace
      ? 'Main graph'
      : editor.document.subgraphs.values
                .where((signature) => signature.spaceId == spaceId)
                .firstOrNull
                ?.name ??
            'Subgraph';

  @override
  List<GraphNodeChoice> nodeChoices() {
    final plugins = editor.definitions.plugins;
    final space = editor.graph.activeSpace!;
    final choices = <_Choice>[];
    for (final definition
        in editor.definitions.definitions.definitions.values) {
      final type = definition.type;
      if (type == 'showrunner.parameter' ||
          type == 'showrunner.subgraphCall' ||
          hiddenNodeTypes.contains(type)) {
        continue;
      }
      final plugin = automationNodePlugin(type);
      if (plugin != null && !plugins.isPluginEnabledId(PluginId(plugin))) {
        continue;
      }
      final data = editor.definitions.defaultData(type);
      if (dataOperationsOf(type) case final operations?) {
        for (final (index, entry) in operations.entries.indexed) {
          choices.add(
            _Choice(
              _choice(type, entry.value.label, {
                ...data,
                'config': {...data['config'] as Map, 'operation': entry.key},
              }, variant: entry.key),
              operation: index,
            ),
          );
        }
        continue;
      }
      final label = definition.label(
        NodeDefinitionContext(
          document: editor.graph.document,
          space: space,
          node: GraphNode(id: 'palette', type: type, data: data),
        ),
      );
      choices.add(_Choice(_choice(type, label, data)));
    }
    for (final signature in editor.document.subgraphs.values) {
      choices.add(
        _Choice(
          _choice('showrunner.subgraphCall', 'Call ${signature.name}', {
            'subgraphId': signature.id,
            'arguments': {},
          }, variant: signature.id),
        ),
      );
    }
    for (final parameter
        in editor.activeSubgraph?.parameters ?? <AutomationParameter>[]) {
      choices.add(
        _Choice(
          _choice('showrunner.parameter', 'Parameter: ${parameter.name}', {
            'parameterId': parameter.id,
          }, variant: parameter.id),
        ),
      );
    }
    choices.sort();
    return [for (final item in choices) item.choice];
  }

  GraphNodeChoice _choice(
    String type,
    String label,
    GraphJson data, {
    String? variant,
  }) {
    final group = AutomationNodeGroup.of(type);
    return GraphNodeChoice(
      key: variant == null ? type : '$type:$variant',
      label: label,
      category: _category(type),
      kind: group,
      icon: switch (group) {
        AutomationNodeGroup.trigger => Icons.bolt,
        AutomationNodeGroup.action => Icons.play_arrow,
        AutomationNodeGroup.flow => automationFlowIcon(type),
      },
      color: group.color,
      keywords: type,
      create: () => GraphNode(id: newGraphId(), type: type, data: data),
    );
  }

  GraphNodeCategory _category(String type) {
    final shelf = switch (type) {
      'showrunner.subgraphCall' ||
      'showrunner.parameter' => AutomationNodeCategory.subgraphs,
      _ => AutomationNodeCategory.of(type),
    };
    if (shelf != null) {
      return GraphNodeCategory(
        key: 'builtin/${shelf.name}',
        label: shelf.label,
        section: _builtInSection,
        order: shelf.index,
        icon: (size) => PluginIconTile.icon(
          automationCategoryIcon(shelf),
          color: Color(shelf.color),
          size: size,
        ),
      );
    }
    final plugin = automationNodePlugin(type)!;
    return GraphNodeCategory(
      key: 'plugin/$plugin',
      label: _pluginName(plugin),
      section: _pluginSection,
      splitKinds: true,
      icon: (size) => PluginIconTile.plugin(plugin, size: size),
    );
  }
}

/// Sorts by category and name. Operations of one action come first and keep
/// their natural order (add, subtract, …).
final class _Choice implements Comparable<_Choice> {
  const _Choice(this.choice, {this.operation});
  final GraphNodeChoice choice;
  final int? operation;

  @override
  int compareTo(_Choice other) {
    int text(String a, String b) => a.toLowerCase().compareTo(b.toLowerCase());
    final category = text(choice.category.label, other.choice.category.label);
    if (category != 0) return category;
    final (mine, theirs) = (operation, other.operation);
    if (mine != null || theirs != null) {
      if (mine == null) return 1;
      if (theirs == null) return -1;
      if (choice.keywords == other.choice.keywords) {
        return mine.compareTo(theirs);
      }
    }
    return text(choice.label, other.choice.label);
  }
}
