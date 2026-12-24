import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../../features/plugins/plugin_icon_tile.dart';
import '../../../graph/editor/graph_editor_adapter.dart';
import '../../../graph/editor/graph_node_choice.dart';
import 'controller.dart';
import 'model.dart';
import 'shader_node_definitions.dart';

/// Names, icons and nodes of shaders in the shared graph editor.
final class ShaderGraphAdapter extends GraphEditorAdapter {
  const ShaderGraphAdapter(this.editor, {required this.session});
  final ShaderEditorController editor;
  @override
  final Object session;

  @override
  GraphController get graph => editor.graph;
  @override
  String get nodeSearchHint => 'Search shader nodes';

  static String? _categoryOf(String type) =>
      shaderNodeDefinitionById[shaderDefinitionIdOf(type)]?.category;

  @override
  Color nodeColor(String type) => Color(shaderCategoryColor(_categoryOf(type)));

  @override
  Widget nodeIcon(String type, {Color? color, double size = 24}) =>
      PluginIconTile.icon(
        _categoryIcon(_categoryOf(type)),
        color: color ?? nodeColor(type),
        size: size,
      );

  @override
  String nodeOrigin(String type) => _categoryOf(type) ?? 'Unknown';
  @override
  String nodeKind(String type) => nodeOrigin(type);
  @override
  String spaceName(String spaceId) => 'Shader';

  @override
  Color portColor(ResolvedPort port) => switch (port.dataType) {
    'shader.float' => const Color(0xff5aa9ff),
    'shader.vec2' => const Color(0xff4dd0e1),
    'shader.vec3' => const Color(0xffc58af9),
    'shader.vec4' => const Color(0xfff48fb1),
    _ => super.portColor(port),
  };

  @override
  List<GraphNodeChoice> nodeChoices() => [
    for (final definition in shaderNodeDefinitions)
      GraphNodeChoice(
        key: definition.id,
        label: definition.name,
        category: GraphNodeCategory(
          key: definition.category,
          label: definition.category,
          icon: (size) => PluginIconTile.icon(
            _categoryIcon(definition.category),
            color: Color(shaderCategoryColor(definition.category)),
            size: size,
          ),
        ),
        icon: _categoryIcon(definition.category),
        color: Color(shaderCategoryColor(definition.category)),
        create: () => createShaderNode(newGraphId(), definition.id),
      ),
  ];
}

IconData _categoryIcon(String? category) => switch (category) {
  'Input' => Icons.input,
  'Output' => Icons.output,
  'Color' => Icons.palette_outlined,
  'Math' => Icons.calculate_outlined,
  'Vector' => Icons.open_with,
  'Noise' => Icons.grain,
  'Terrain' => Icons.terrain,
  'Lighting' => Icons.light_mode_outlined,
  _ => Icons.extension_outlined,
};
