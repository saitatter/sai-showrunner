import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes/sai_nodes.dart' show GraphNodeViewModel;
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../controller/graph_fields.dart';
import 'graph_editor_adapter.dart';
import 'graph_editor_style.dart';
import 'graph_node_field.dart';

const _metrics = NodeGeometryEngine();

/// Canvas card for one node. Rows follow [NodeGeometryEngine], which also
/// places the ports, so heights must not change independently of it.
class GraphNodeCard extends StatelessWidget {
  const GraphNodeCard({
    super.key,
    required this.node,
    required this.adapter,
    this.action,
  });
  final GraphNodeViewModel node;
  final GraphEditorAdapter adapter;

  /// Control at the end of the header, such as a run button.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    const theme = graphEditorTheme;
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
                                ? _portLabel(inputs[row])
                                : const SizedBox.shrink(),
                          ),
                          if (row < inputs.length && row < outputs.length)
                            const SizedBox(width: 8),
                          Expanded(
                            child: row < outputs.length
                                ? _portLabel(outputs[row])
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
                        child: GraphNodeField(
                          key: ValueKey('${node.node.id}/${field.id}'),
                          field: field,
                          value: graphFieldValue(node.node, field),
                          onChanged: (value) =>
                              adapter.updateField(node.node.id, field, value),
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
    return Row(
      children: [
        adapter.nodeIcon(type, color: accent),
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
                adapter.nodeOrigin(type),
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
        ?action,
      ],
    );
  }

  Widget _portLabel(ResolvedPort port) =>
      GraphPortLabel(port, color: adapter.portColor(port));
}

/// Connected ports are filled, so loose inputs stand out at a glance.
class GraphPortDot extends StatelessWidget {
  const GraphPortDot({
    super.key,
    required this.port,
    required this.color,
    required this.connected,
  });
  final ResolvedPort port;
  final Color color;
  final bool connected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(port.kind == GraphPortKind.control ? 0 : 1.5),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: connected ? color : graphEditorTheme.background,
          border: Border.all(color: color, width: 2),
        ),
      ),
    );
  }
}

class GraphPortLabel extends StatelessWidget {
  const GraphPortLabel(this.port, {super.key, required this.color});
  final ResolvedPort port;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final output = port.direction == GraphPortDirection.output;
    final control = port.kind == GraphPortKind.control;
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
