import 'package:material_ui/material_ui.dart';
import '../../features/plugins/plugin_icon_tile.dart';
import '../definitions/showrunner_graph_types.dart';
import '../definitions/showrunner_node_catalog.dart';
import '../editor/graph_node_choice.dart';

enum AutomationNodeGroup implements GraphNodeKind {
  trigger('Trigger', 'Triggers', Color(0xffe9aaff)),
  action('Action', 'Actions', Color(0xff9b7bff)),
  flow('Flow', 'Flow', Color(0xff64b5f6));

  const AutomationNodeGroup(this.label, this.pluralLabel, this.color);
  @override
  final String label;
  @override
  final String pluralLabel;
  @override
  final Color color;

  static AutomationNodeGroup of(String type) =>
      switch (automationNodeKind(type)) {
        'trigger' => trigger,
        'action' => action,
        _ => flow,
      };
}

/// The plugin that owns a trigger or action node, or null for built-in nodes.
String? automationNodePlugin(String type) =>
    (decodeContractNodeType(type, 'trigger') ??
            decodeContractNodeType(type, 'action'))
        ?.$1;

IconData automationCategoryIcon(AutomationNodeCategory category) =>
    switch (category) {
      AutomationNodeCategory.logic => Icons.call_split,
      AutomationNodeCategory.math => Icons.calculate_outlined,
      AutomationNodeCategory.text => Icons.text_fields,
      AutomationNodeCategory.lists => Icons.format_list_bulleted,
      AutomationNodeCategory.conversion => Icons.swap_horiz,
      AutomationNodeCategory.variables => Icons.data_object,
      AutomationNodeCategory.time => Icons.schedule,
      AutomationNodeCategory.automations => Icons.playlist_play,
      AutomationNodeCategory.subgraphs => Icons.account_tree_outlined,
    };

IconData automationFlowIcon(String type) => switch (automationNodeKind(type)) {
  'if' || 'switch' => Icons.call_split,
  'for' || 'forEach' || 'while' => Icons.loop,
  'variable' => Icons.data_object,
  'subgraphCall' => Icons.account_tree_outlined,
  'parameter' => Icons.input,
  'return' => Icons.keyboard_return,
  'break' || 'continue' => Icons.alt_route,
  _ => Icons.extension_outlined,
};

/// Built-in contract nodes show what they do; integrations show their logo.
Widget automationNodeIcon(
  String type, {
  required Color color,
  double size = 24,
}) {
  final plugin = automationNodePlugin(type);
  final category = AutomationNodeCategory.of(type);
  if (plugin != null && category == null) {
    return PluginIconTile.plugin(plugin, size: size);
  }
  return PluginIconTile.icon(
    plugin == null || category == null
        ? automationFlowIcon(type)
        : automationCategoryIcon(category),
    color: color,
    size: size,
  );
}
