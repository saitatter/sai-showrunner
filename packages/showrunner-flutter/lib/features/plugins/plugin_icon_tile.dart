import 'package:material_ui/material_ui.dart';

import 'metadata.dart';

/// Tinted square carrying a plugin's icon, or [icon] for host-owned items.
class PluginIconTile extends StatelessWidget {
  const PluginIconTile.plugin(String this.pluginId, {super.key, this.size = 28})
    : icon = null,
      color = null;
  const PluginIconTile.icon(
    IconData this.icon, {
    super.key,
    required Color this.color,
    this.size = 28,
  }) : pluginId = null;

  final String? pluginId;
  final IconData? icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final id = pluginId;
    final tint = color ?? pluginColorFor(id!);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(size * .22),
      ),
      child: id == null
          ? Icon(icon, size: size * .6, color: tint)
          : pluginIconWidgetFor(id, size: size * .6, color: tint),
    );
  }
}
