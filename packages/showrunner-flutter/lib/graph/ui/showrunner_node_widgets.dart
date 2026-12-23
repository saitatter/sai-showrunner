import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes/sai_nodes.dart' show GraphNodeViewModel;
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../controller/automation_editor_controller.dart';
import '../definitions/showrunner_node_catalog.dart';
import 'automation_node_field.dart';
import 'automation_node_style.dart';

const _metrics = NodeGeometryEngine();

/// Canvas card for one node. Rows follow [NodeGeometryEngine], which also
/// places the ports, so heights must not change independently of it.
class ShowrunnerNodeCard extends StatelessWidget {
  const ShowrunnerNodeCard({
    super.key,
    required this.node,
    required this.editor,
    this.onRun,
  });
  final GraphNodeViewModel node;
  final AutomationEditorController editor;
  final VoidCallback? onRun;

  @override
  Widget build(BuildContext context) {
    const theme = automationGraphTheme;
    final accent = node.unresolved ? theme.error : Color(node.style.color);
    final ports = node.structure?.ports ?? const <ResolvedPort>[];
    final inputs = [
      for (final port in ports)
        if (port.direction == GraphPortDirection.input) port,
    ];
    final outputs = [
      for (final port in ports)
        if (port.direction == GraphPortDirection.output) port,
    ];
    final rows = inputs.length > outputs.length
        ? inputs.length
        : outputs.length;
    // Row heights are fixed by the shared geometry; canvas zoom enlarges text.
    return MediaQuery.withNoTextScaling(
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: Border.all(color: accent.withValues(alpha: .85), width: 1.5),
          borderRadius: BorderRadius.circular(theme.cornerRadius),
        ),
        child: Material(
          color: Color.alphaBlend(accent.withValues(alpha: .06), theme.node),
          borderRadius: BorderRadius.circular(theme.cornerRadius),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: _metrics.headerHeight,
                padding: const EdgeInsets.only(left: 8, right: 6),
                color: accent.withValues(alpha: .2),
                child: _header(accent),
              ),
              if (!node.presentation.collapsed) ...[
                for (var row = 0; row < rows; row++)
                  SizedBox(
                    height: _metrics.rowHeight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      child: Row(
                        children: [
                          Expanded(
                            child: row < inputs.length
                                ? ShowrunnerPortLabel(inputs[row])
                                : const SizedBox.shrink(),
                          ),
                          if (row < inputs.length && row < outputs.length)
                            const SizedBox(width: 8),
                          Expanded(
                            child: row < outputs.length
                                ? ShowrunnerPortLabel(outputs[row])
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),
                for (final field
                    in node.structure?.fields ?? const <ResolvedField>[])
                  if (field.metadata['placement'] != 'inspector')
                    SizedBox(
                      height: _metrics.fieldHeight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: AutomationNodeField(
                          key: ValueKey('${node.node.id}/${field.id}'),
                          field: field,
                          value: _value(field),
                          onChanged: (value) =>
                              editor.updateField(node.node.id, field, value),
                        ),
                      ),
                    ),
                if (node.unresolved)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(
                      'Unresolved definition',
                      style: TextStyle(color: theme.error, fontSize: 11),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(Color accent) {
    final type = node.node.type;
    final group = AutomationNodeGroup.of(type);
    final pluginId = automationNodePlugin(type);
    final owner =
        AutomationNodeCategory.of(type)?.label ??
        (pluginId == null
            ? null
            : editor.definitions.plugins.findPlugin(pluginId)?.name ??
                  pluginId);
    return Row(
      children: [
        automationNodeIcon(type, color: accent, size: 24),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                node.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                owner == null || group == AutomationNodeGroup.flow
                    ? owner ?? group.label
                    : '$owner · ${group.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .62),
                  fontSize: 10,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
        if (onRun != null)
          Tooltip(
            message: 'Run from this node',
            child: InkResponse(
              onTap: onRun,
              radius: 14,
              mouseCursor: SystemMouseCursors.click,
              child: const Padding(
                padding: EdgeInsets.all(3),
                child: Icon(
                  Icons.play_circle_fill,
                  size: 20,
                  color: Color(0xff69c878),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Object? _value(ResolvedField field) {
    Object? value = node.node.data;
    for (final key in field.dataPath) {
      value = value is Map ? value[key] : null;
    }
    return value;
  }
}

/// Connected ports are filled, so loose inputs stand out at a glance.
class ShowrunnerPortDot extends StatelessWidget {
  const ShowrunnerPortDot({
    super.key,
    required this.port,
    required this.connected,
  });
  final ResolvedPort port;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    final color = automationPortColor(port);
    return Padding(
      padding: EdgeInsets.all(port.kind == GraphPortKind.control ? 0 : 1.5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: connected ? color : automationGraphTheme.background,
          border: Border.all(color: color, width: 2),
        ),
      ),
    );
  }
}

class ShowrunnerPortLabel extends StatelessWidget {
  const ShowrunnerPortLabel(this.port, {super.key});
  final ResolvedPort port;

  @override
  Widget build(BuildContext context) {
    final output = port.direction == GraphPortDirection.output;
    final control = port.kind == GraphPortKind.control;
    final color = automationPortColor(port);
    final children = [
      Flexible(
        child: Text(
          port.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: output ? TextAlign.right : TextAlign.left,
          style: TextStyle(
            color: control ? Colors.white : const Color(0xffc3c9d8),
            fontSize: 11,
            fontWeight: control ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
      if (!control) ...[
        const SizedBox(width: 5),
        Text(switch (port.dataType) {
          'core.string' => 'str',
          'core.number' => 'num',
          'core.boolean' => 'bool',
          'core.object' => 'obj',
          'core.array' => 'arr',
          'core.any' => 'any',
          'showrunner.resource' => 'res',
          _ => port.dataType.split('.').last,
        }, style: TextStyle(color: color.withValues(alpha: .85), fontSize: 9)),
      ],
    ];
    return Tooltip(
      message: control ? port.label : '${port.label} · ${port.dataType}',
      child: Row(
        mainAxisAlignment: output
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: output ? children.reversed.toList() : children,
      ),
    );
  }
}
