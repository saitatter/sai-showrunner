import 'package:sai_nodes_core/sai_nodes_core.dart';
import 'automation_editor_controller.dart';

/// Space kept between a group's border and its nodes; the title bar needs 28.
const groupPadding = 36.0;

const groupColors = <(String, int)>[
  ('Blue', 0xff64b5f6),
  ('Violet', 0xff9b7bff),
  ('Pink', 0xfff472b6),
  ('Orange', 0xffff8a65),
  ('Yellow', 0xffffc46b),
  ('Green', 0xff69c878),
  ('Teal', 0xff4dd0e1),
  ('Gray', 0xffa7afc2),
];

int groupColor(GraphFrame group) => switch (group.metadata['color']) {
  final int color => color,
  _ => groupColors.first.$2,
};

/// Groups are canvas frames: a named, coloured area that owns whatever lies
/// inside it, so moving a node in or out is all it takes to change membership.
extension AutomationGroups on AutomationEditorController {
  /// Wraps the selected nodes, or adds an empty group at [emptyAt].
  String createGroup(
    Map<String, GraphRect> nodeBounds, {
    required GraphPoint emptyAt,
  }) {
    final members = [for (final id in graph.selection.nodes) ?nodeBounds[id]];
    final id = newGraphId();
    graph.execute(
      CreateFrameCommand(
        graph.activeSpaceId!,
        GraphFrame(
          id: id,
          title: 'Group',
          bounds: members.isEmpty
              ? GraphRect(emptyAt.x, emptyAt.y, 420, 260)
              : members.reduce((a, b) => a.union(b)).inflate(groupPadding),
          memberNodeIds: members.isEmpty ? const {} : graph.selection.nodes,
          metadata: {
            'membership': 'contains',
            'padding': groupPadding,
            'color': groupColors.first.$2,
          },
        ),
      ),
      label: 'Create group',
    );
    graph.select(GraphSelection(frames: {id}));
    return id;
  }

  /// Edits the group as it is now, not as it was when a control was built.
  void updateGroup(
    String id,
    GraphFrame Function(GraphFrame group) update, {
    String label = 'Edit group',
  }) {
    final group = graph.activeSpace?.frames[id];
    if (group == null) return;
    graph.execute(
      UpdateFrameCommand(graph.activeSpaceId!, update(group)),
      label: label,
      coalesceKey: (id, label),
    );
  }

  void setGroupColor(String id, int color) => updateGroup(
    id,
    (group) => group.copyWith(metadata: {...group.metadata, 'color': color}),
    label: 'Change group color',
  );

  void removeGroup(String id, {bool withNodes = false}) => graph.execute(
    RemoveFrameCommand(graph.activeSpaceId!, id, removeMembers: withNodes),
    label: withNodes ? 'Delete group and nodes' : 'Ungroup',
  );
}
