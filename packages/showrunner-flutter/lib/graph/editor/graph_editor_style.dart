import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes/sai_nodes.dart' show GraphEditorTheme;
import 'package:sai_nodes_core/sai_nodes_core.dart';

const graphEditorTheme = GraphEditorTheme(
  background: Color(0xff101217),
  grid: Color(0xff2c313d),
  node: Color(0xff171a22),
  border: Color(0xff32384a),
  text: Color(0xffe4e8f2),
  selected: Color(0xffffdf6b),
  control: Color(0xffd3bfff),
  data: Color(0xff5aa9ff),
  error: Color(0xffff7b7b),
  running: Color(0xff34d399),
  connectionWidth: 2.25,
);

Color graphPortColor(ResolvedPort port) => port.kind == GraphPortKind.control
    ? graphEditorTheme.control
    : switch (port.dataType) {
        'core.string' => const Color(0xff7bd88f),
        'core.number' => const Color(0xff5aa9ff),
        'core.boolean' => const Color(0xfff5b942),
        'core.object' => const Color(0xffc58af9),
        'core.array' => const Color(0xff4dd0e1),
        'core.any' => const Color(0xffa7afc2),
        _ => const Color(0xfff48fb1),
      };
