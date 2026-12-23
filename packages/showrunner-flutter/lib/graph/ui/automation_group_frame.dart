import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../controller/graph_groups.dart';

/// Canvas look of a node group. The title bar is the 28 px drag handle of the
/// underlying frame.
class AutomationGroupFrame extends StatelessWidget {
  const AutomationGroupFrame({
    super.key,
    required this.group,
    required this.selected,
  });
  final GraphFrame group;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = Color(groupColor(group));
    final nodes = group.memberNodeIds.length;
    return MediaQuery.withNoTextScaling(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: color.withValues(alpha: selected ? 1 : .7),
            width: selected ? 2.5 : 1.5,
          ),
        ),
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: .26),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(7),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    group.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$nodes ${nodes == 1 ? 'node' : 'nodes'}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .75),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
