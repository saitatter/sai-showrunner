import 'package:material_ui/material_ui.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../design_system/controls/controls.dart';
import '../../design_system/tokens/tokens.dart';
import '../controller/graph_fields.dart';
import '../controller/graph_groups.dart';
import 'graph_editor_adapter.dart';
import 'graph_inspector_card.dart';
import 'graph_value_input.dart';
import 'graph_workspace_commands.dart';

/// Context panel for the canvas selection: a title naming what is selected,
/// then one card per concern. The host supplies the cards of its own nodes.
class GraphInspector extends StatelessWidget {
  const GraphInspector({
    super.key,
    required this.adapter,
    required this.workspace,
    required this.onClose,
    required this.documentLabel,
    required this.documentCards,
    required this.nodeCards,
    this.trailingCards = const [],
  });
  final GraphEditorAdapter adapter;
  final GraphWorkspaceCommands workspace;
  final VoidCallback onClose;

  /// What is open, and its settings, while nothing is selected.
  final String documentLabel;
  final List<Widget> documentCards;
  final List<Widget> Function(GraphSpace space, GraphNode node) nodeCards;
  final List<Widget> trailingCards;

  GraphController get graph => adapter.graph;

  @override
  Widget build(BuildContext context) {
    final space = graph.activeSpace;
    final selection = graph.selection;
    final node = space?.nodes[selection.nodes.firstOrNull];
    final group = space?.frames[selection.frames.firstOrNull];
    final connection = space?.connections[selection.connections.firstOrNull];
    final (eyebrow, title, cards) = switch (null) {
      _ when space != null && selection.nodes.length > 1 => (
        'Selection',
        '${selection.nodes.length} nodes',
        [_selectionCard()],
      ),
      _ when space != null && node != null => (
        adapter.nodeKind(node.type),
        adapter.nodeTitle(space, node),
        nodeCards(space, node),
      ),
      _ when group != null => (
        'Node group',
        group.title.isEmpty ? 'Untitled group' : group.title,
        [_groupCard(group)],
      ),
      _ when space != null && connection != null => (
        'Connection',
        connection.kind == GraphConnectionKind.control ? 'Flow' : 'Value',
        [_connectionCard(space, connection)],
      ),
      _ => (
        documentLabel,
        'Select a node',
        [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Click a node to edit it. Right-click the canvas to add nodes, '
              'groups and comments.',
              style: TextStyle(color: ShowRunnerColors.textMuted, height: 1.4),
            ),
          ),
          ...documentCards,
        ],
      ),
    };
    final issues = graph.resolution.diagnostics;
    return Material(
      color: ShowRunnerColors.panel,
      shape: const Border(
        left: BorderSide(color: ShowRunnerColors.panelBorder),
      ),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _Header(
            eyebrow: eyebrow,
            title: title,
            color: node == null || selection.nodes.length > 1
                ? ShowRunnerColors.primary
                : adapter.nodeColor(node.type),
            onClose: onClose,
          ),
          ...cards,
          if (issues.isNotEmpty)
            GraphInspectorCard(
              title: 'Graph Health',
              icon: Icons.warning_amber,
              iconColor: const Color(0xffffc46b),
              trailing: '${issues.length}',
              children: [
                for (final issue in issues.take(20))
                  GraphInspectorLink(
                    title: issue.message,
                    maxLines: 3,
                    onTap: issue.spaceId == null
                        ? null
                        : () => workspace.focusNode(
                            issue.spaceId!,
                            issue.entityId,
                          ),
                  ),
              ],
            ),
          ...trailingCards,
        ],
      ),
    );
  }

  Widget _selectionCard() => GraphInspectorCard(
    title: 'Selected nodes',
    icon: Icons.select_all,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          GraphInspectorButton(
            label: 'Group',
            icon: Icons.select_all,
            onPressed: workspace.group,
          ),
          GraphInspectorButton(
            label: 'Delete',
            icon: Icons.delete_outline,
            onPressed: graph.deleteSelection,
          ),
        ],
      ),
    ],
  );

  Widget _connectionCard(GraphSpace space, GraphConnection connection) {
    String end(PortRef ref) {
      final node = space.nodes[ref.nodeId];
      final port = graph.resolution.structures[space.id]?[ref.nodeId]?.port(
        ref.portId,
      );
      return '${node == null ? ref.nodeId : adapter.nodeTitle(space, node)}'
          ' · ${port?.label ?? ref.portId}';
    }

    return GraphInspectorCard(
      key: ValueKey('${connection.id}/connection'),
      title: 'Details',
      icon: Icons.polyline_outlined,
      children: [
        GraphInspectorFact('From', end(connection.from)),
        GraphInspectorFact('To', end(connection.to)),
        Align(
          alignment: Alignment.centerLeft,
          child: GraphInspectorButton(
            label: 'Delete connection',
            icon: Icons.link_off,
            onPressed: graph.deleteSelection,
          ),
        ),
      ],
    );
  }

  Widget _groupCard(GraphFrame group) {
    final nodes = group.memberNodeIds.length;
    return GraphInspectorCard(
      key: ValueKey('${group.id}/group'),
      title: 'Group',
      icon: Icons.select_all,
      trailing: '$nodes ${nodes == 1 ? 'node' : 'nodes'}',
      children: [
        GraphValueInput(
          key: ValueKey('${group.id}/title'),
          field: ResolvedField(
            id: 'title',
            label: 'Name',
            kind: GraphFieldKind.string,
          ),
          value: group.title,
          onChanged: (value) => graph.updateGroup(
            group.id,
            (group) => group.copyWith(title: value as String),
            label: 'Rename group',
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Color',
          style: TextStyle(color: ShowRunnerColors.textMuted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (name, color) in groupColors)
              _Swatch(
                name: name,
                color: Color(color),
                selected: groupColor(group) == color,
                onTap: () => graph.setGroupColor(group.id, color),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(child: Text('Resize to fit its nodes')),
            SrCompactSwitch(
              label: 'Resize to fit its nodes',
              value: group.autoFit,
              onChanged: (value) => graph.updateGroup(
                group.id,
                (group) => group.copyWith(autoFit: value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'Drag nodes into the group to add them, or out to remove them.',
          style: TextStyle(color: ShowRunnerColors.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            GraphInspectorButton(
              label: 'Fit now',
              icon: Icons.fit_screen_outlined,
              onPressed: nodes == 0 ? null : () => workspace.fitGroup(group.id),
            ),
            GraphInspectorButton(
              label: 'Ungroup',
              icon: Icons.deselect,
              onPressed: () => graph.removeGroup(group.id),
            ),
            GraphInspectorButton(
              label: 'Delete with nodes',
              icon: Icons.delete_outline,
              onPressed: () => graph.removeGroup(group.id, withNodes: true),
            ),
          ],
        ),
      ],
    );
  }
}

/// Name and description of the selected node.
class GraphNodeDetailsCard extends StatelessWidget {
  GraphNodeDetailsCard({
    required this.adapter,
    required this.space,
    required this.node,
    this.facts = const [],
    this.actions = const [],
  }) : super(key: ValueKey('${node.id}/details'));
  final GraphEditorAdapter adapter;
  final GraphSpace space;
  final GraphNode node;

  /// Label and value of what is shown below the node's type.
  final List<(String, String)> facts;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => GraphInspectorCard(
    title: 'Details',
    icon: Icons.info_outline,
    children: [
      GraphValueInput(
        key: ValueKey('${node.id}/title'),
        field: ResolvedField(
          id: 'title',
          label: 'Title',
          kind: GraphFieldKind.string,
        ),
        value: space.nodePresentations[node.id]?.title,
        onChanged: (value) => adapter.graph.execute(
          SetNodeTitleCommand(space.id, node.id, value as String),
          label: 'Rename node',
          coalesceKey: (node.id, 'title'),
        ),
      ),
      const SizedBox(height: 12),
      GraphInspectorFact('Type', adapter.nodeTypeName(space, node)),
      for (final (label, value) in facts) GraphInspectorFact(label, value),
      if (actions.isNotEmpty)
        Wrap(spacing: 8, runSpacing: 8, children: actions),
    ],
  );
}

/// Every field of the selected node. [fieldBuilder] may replace the editor of
/// a field; [onValidityChanged] reports drafts that are not stored.
class GraphNodeSettingsCard extends StatelessWidget {
  GraphNodeSettingsCard({
    required this.adapter,
    required this.space,
    required this.node,
    this.fieldBuilder,
    this.onValidityChanged,
  }) : super(key: ValueKey('${node.id}/configure'));
  final GraphEditorAdapter adapter;
  final GraphSpace space;
  final GraphNode node;
  final Widget? Function(
    ResolvedField field,
    Object? value,
    ValueChanged<Object?> onChanged,
  )?
  fieldBuilder;
  final void Function(ResolvedField field, bool valid)? onValidityChanged;

  @override
  Widget build(BuildContext context) {
    final structure = adapter.graph.resolution.structures[space.id]?[node.id];
    final fields = structure?.fields ?? const <ResolvedField>[];
    return GraphInspectorCard(
      title: 'Configure',
      icon: Icons.tune,
      children: [
        if (structure == null)
          const Text(
            'Definition unavailable. Node data and connections are preserved.',
          )
        else if (fields.isEmpty)
          const Text(
            'This node has no settings.',
            style: TextStyle(color: ShowRunnerColors.textMuted),
          ),
        for (final (index, field) in fields.indexed) ...[
          if (index > 0) const SizedBox(height: 14),
          _field(field),
        ],
      ],
    );
  }

  Widget _field(ResolvedField field) {
    final value = graphFieldValue(node, field);
    void changed(Object? value) => adapter.updateField(node.id, field, value);
    return fieldBuilder?.call(field, value, changed) ??
        GraphValueInput(
          key: ValueKey('${node.id}/${field.id}'),
          field: field,
          value: value,
          onChanged: changed,
          onValidityChanged: onValidityChanged == null
              ? null
              : (valid) => onValidityChanged!(field, valid),
        );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.eyebrow,
    required this.title,
    required this.color,
    required this.onClose,
  });
  final String eyebrow;
  final String title;
  final Color color;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              eyebrow.toUpperCase(),
              style: TextStyle(
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),
      IconButton(
        tooltip: 'Close inspector',
        onPressed: onClose,
        icon: const Icon(Icons.close, size: 17),
        constraints: const BoxConstraints.tightFor(width: 32, height: 32),
        padding: EdgeInsets.zero,
      ),
    ],
  );
}

class GraphInspectorLink extends StatelessWidget {
  const GraphInspectorLink({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.maxLines = 1,
    this.selected = false,
  });
  final String title;
  final String? subtitle;
  final int maxLines;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? ShowRunnerColors.accentSoft : Colors.transparent,
    borderRadius: BorderRadius.circular(4),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
            if (subtitle case final subtitle?)
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ShowRunnerColors.textMuted,
                  fontSize: 12,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: name,
    child: Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(
            color: selected ? Colors.white : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          onTap: onTap,
          child: SizedBox.square(
            dimension: 26,
            child: selected
                ? const Icon(Icons.check, size: 16, color: Color(0xff14161c))
                : null,
          ),
        ),
      ),
    ),
  );
}
