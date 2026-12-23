import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../design_system/tokens/tokens.dart';
import '../../features/plugins/plugin_icon_tile.dart';
import '../../plugins/registry/plugin_registry.dart';
import '../controller/automation_editor_controller.dart';
import '../definitions/showrunner_node_catalog.dart';
import '../domain/automation_document.dart';
import 'automation_node_style.dart';

/// Opens the node menu at [anchor] (global coordinates), or centred without one.
Future<GraphNode?> showAutomationNodePicker(
  BuildContext context, {
  required AutomationEditorController editor,
  Offset? anchor,
  AutomationNodeFilter initialFilter = AutomationNodeFilter.all,
}) => showDialog<GraphNode>(
  context: context,
  barrierColor: const Color(0x33000000),
  builder: (context) => CustomSingleChildLayout(
    delegate: _PickerLayout(anchor),
    child: AutomationNodePicker(editor: editor, initialFilter: initialFilter),
  ),
);

enum AutomationNodeFilter {
  all('All', ShowRunnerColors.accentText),
  builtIn('Built-in', Color(0xff64b5f6)),
  plugins('Plugins', Color(0xff9b7bff)),
  triggers('Triggers', Color(0xffe9aaff));

  const AutomationNodeFilter(this.label, this.color);
  final String label;
  final Color color;
}

class _PickerLayout extends SingleChildLayoutDelegate {
  const _PickerLayout(this.anchor);
  final Offset? anchor;
  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(
        Size(
          math.min(400, math.max(0, constraints.maxWidth - _margin * 2)),
          math.min(560, math.max(0, constraints.maxHeight - _margin * 2)),
        ),
      );

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final wanted =
        anchor ??
        Offset(
          (size.width - childSize.width) / 2,
          (size.height - childSize.height) / 2,
        );
    double fit(double value, double available) =>
        value.clamp(_margin, math.max(_margin, available - _margin));
    return Offset(
      fit(wanted.dx, size.width - childSize.width),
      fit(wanted.dy, size.height - childSize.height),
    );
  }

  @override
  bool shouldRelayout(_PickerLayout old) => old.anchor != anchor;
}

final class _Choice {
  const _Choice({
    required this.type,
    required this.label,
    required this.category,
    required this.group,
    required this.data,
    this.builtIn,
    this.pluginId,
    this.operation,
  });
  final String type;
  final String label;

  /// Plugin display name, or the label of [builtIn].
  final String category;
  final AutomationNodeCategory? builtIn;
  final String? pluginId;

  /// Preset operation of a multi-purpose data action.
  final String? operation;
  final AutomationNodeGroup group;
  final GraphJson data;

  String get key => operation != null
      ? '$type:$operation'
      : switch (data) {
          {'subgraphId': final id} => '$type:$id',
          {'parameterId': final id} => '$type:$id',
          _ => type,
        };
}

sealed class _Row {
  const _Row();
}

final class _SectionRow extends _Row {
  const _SectionRow(this.label, this.color, {this.indent = 0});
  final String label;
  final Color color;
  final double indent;
}

final class _CategoryRow extends _Row {
  const _CategoryRow(this.key, this.choices, this.expanded);
  final String key;
  final List<_Choice> choices;
  final bool expanded;
}

final class _ChoiceRow extends _Row {
  const _ChoiceRow(this.choice, {required this.searching});
  final _Choice choice;
  final bool searching;
}

/// Command menu for adding nodes: built-in nodes by purpose, integrations by
/// plugin, or type to search all.
class AutomationNodePicker extends StatefulWidget {
  const AutomationNodePicker({
    super.key,
    required this.editor,
    this.initialFilter = AutomationNodeFilter.all,
  });
  final AutomationEditorController editor;
  final AutomationNodeFilter initialFilter;
  @override
  State<AutomationNodePicker> createState() => _AutomationNodePickerState();
}

class _AutomationNodePickerState extends State<AutomationNodePicker> {
  static const _rowHeight = 36.0;

  final _scroll = ScrollController();
  final _expanded = <String>{};
  late final List<_Choice> _choices = _loadChoices();
  late AutomationNodeFilter _filter = widget.initialFilter;
  String _query = '';
  List<_Row> _rows = const [];
  int? _highlighted;

  @override
  void initState() {
    super.initState();
    _rows = _buildRows();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  List<_Choice> _loadChoices() {
    final editor = widget.editor;
    final plugins = editor.definitions.plugins;
    final choices = <_Choice>[];
    for (final definition
        in editor.definitions.definitions.definitions.values) {
      final type = definition.type;
      if (type == 'showrunner.parameter' ||
          type == 'showrunner.subgraphCall' ||
          hiddenNodeTypes.contains(type)) {
        continue;
      }
      final pluginId = automationNodePlugin(type);
      if (pluginId != null && !plugins.isPluginEnabledId(PluginId(pluginId))) {
        continue;
      }
      final data = editor.definitions.defaultData(type);
      final node = GraphNode(id: 'palette', type: type, data: data);
      final document = editor.graph.document;
      final space = editor.graph.activeSpace!;
      final builtIn = AutomationNodeCategory.of(type);
      final category =
          builtIn?.label ??
          (pluginId == null
              ? 'Other'
              : plugins.findPlugin(pluginId)?.name ?? pluginId);
      void add(String label, GraphJson data, {String? operation}) =>
          choices.add(
            _Choice(
              type: type,
              label: label,
              category: category,
              builtIn: builtIn,
              pluginId: pluginId,
              group: AutomationNodeGroup.of(type),
              data: data,
              operation: operation,
            ),
          );
      if (dataOperationsOf(type) case final operations?) {
        for (final entry in operations.entries) {
          add(entry.value.label, {
            ...data,
            'config': {...data['config'] as Map, 'operation': entry.key},
          }, operation: entry.key);
        }
        continue;
      }
      add(
        definition.label(
          NodeDefinitionContext(document: document, space: space, node: node),
        ),
        data,
      );
    }
    for (final signature in editor.document.subgraphs.values) {
      choices.add(
        _Choice(
          type: 'showrunner.subgraphCall',
          label: 'Call ${signature.name}',
          category: AutomationNodeCategory.subgraphs.label,
          builtIn: AutomationNodeCategory.subgraphs,
          group: AutomationNodeGroup.flow,
          data: {'subgraphId': signature.id, 'arguments': {}},
        ),
      );
    }
    for (final parameter
        in editor.activeSubgraph?.parameters ?? <AutomationParameter>[]) {
      choices.add(
        _Choice(
          type: 'showrunner.parameter',
          label: 'Parameter: ${parameter.name}',
          category: AutomationNodeCategory.subgraphs.label,
          builtIn: AutomationNodeCategory.subgraphs,
          group: AutomationNodeGroup.flow,
          data: {'parameterId': parameter.id},
        ),
      );
    }
    return choices..sort((a, b) {
      final category = a.category.toLowerCase().compareTo(
        b.category.toLowerCase(),
      );
      if (category != 0) return category;
      // Operations keep their natural order (add, subtract, …) and come first.
      if (a.operation != null || b.operation != null) {
        if (a.operation == null) return 1;
        if (b.operation == null) return -1;
        if (a.type == b.type) {
          final order = dataOperationsOf(a.type)!.keys.toList();
          return order
              .indexOf(a.operation!)
              .compareTo(order.indexOf(b.operation!));
        }
      }
      return a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
  }

  /// Lower is a closer match; null means the choice does not match.
  static int? _rank(_Choice choice, String query) {
    final label = choice.label.toLowerCase();
    if (label == query) return 0;
    if (label.startsWith(query)) return 1;
    if (label.contains(' $query')) return 2;
    if (label.contains(query)) return 3;
    final all = '$label ${choice.category} ${choice.group.label} ${choice.type}'
        .toLowerCase();
    return query.split(RegExp(r'\s+')).every(all.contains) ? 4 : null;
  }

  List<_Row> _buildRows() {
    final query = _query.trim().toLowerCase();
    final visible = _choices.where(
      (choice) => switch (_filter) {
        AutomationNodeFilter.all => true,
        AutomationNodeFilter.builtIn => choice.builtIn != null,
        AutomationNodeFilter.plugins => choice.builtIn == null,
        AutomationNodeFilter.triggers =>
          choice.group == AutomationNodeGroup.trigger,
      },
    );
    if (query.isNotEmpty) {
      final matches = [
        for (final choice in visible)
          if (_rank(choice, query) case final rank?) (rank, choice),
      ];
      // Stable within a rank, so plugins stay in alphabetical order.
      return [
        for (var rank = 0; rank <= 4; rank++)
          for (final (score, choice) in matches)
            if (score == rank) _ChoiceRow(choice, searching: true),
      ];
    }
    final rows = <_Row>[];
    void category(String key, List<_Choice> choices, {bool split = false}) {
      final expanded = _expanded.contains(key);
      rows.add(_CategoryRow(key, choices, expanded));
      if (!expanded) return;
      for (final group in AutomationNodeGroup.values) {
        final members = choices.where((choice) => choice.group == group);
        if (members.isEmpty) continue;
        if (split && members.length < choices.length) {
          rows.add(_SectionRow(group.pluralLabel, group.color, indent: 22));
        }
        rows.addAll([
          for (final choice in members) _ChoiceRow(choice, searching: false),
        ]);
      }
    }

    final builtIn = {
      for (final shelf in AutomationNodeCategory.values)
        shelf: [
          for (final choice in visible)
            if (choice.builtIn == shelf) choice,
        ],
    }..removeWhere((_, choices) => choices.isEmpty);
    if (builtIn.isNotEmpty) {
      rows.add(_SectionRow('Built-in', AutomationNodeFilter.builtIn.color));
      for (final entry in builtIn.entries) {
        category('builtin/${entry.key.name}', entry.value);
      }
    }
    final plugins = <String, List<_Choice>>{};
    for (final choice in visible) {
      if (choice.builtIn == null) {
        (plugins[choice.pluginId!] ??= []).add(choice);
      }
    }
    if (plugins.isNotEmpty) {
      rows.add(_SectionRow('Plugins', AutomationNodeFilter.plugins.color));
      for (final entry in plugins.entries) {
        category('plugin/${entry.key}', entry.value, split: true);
      }
    }
    return rows;
  }

  void _search(String value) => setState(() {
    _query = value;
    _rows = _buildRows();
    _highlighted = value.trim().isEmpty || _rows.isEmpty ? null : 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  void _selectFilter(AutomationNodeFilter filter) => setState(() {
    _filter = filter;
    _rows = _buildRows();
    _highlighted = _query.trim().isEmpty || _rows.isEmpty ? null : 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  void _toggle(_CategoryRow row) => setState(() {
    if (!_expanded.remove(row.key)) _expanded.add(row.key);
    _rows = _buildRows();
  });

  void _move(int step) {
    if (_rows.isEmpty) return;
    var index = _highlighted ?? (step > 0 ? -1 : _rows.length);
    do {
      index += step;
      if (index < 0 || index >= _rows.length) return;
    } while (_rows[index] is _SectionRow);
    setState(() => _highlighted = index);
    if (!_scroll.hasClients) return;
    final top = index * _rowHeight, bottom = top + _rowHeight;
    final position = _scroll.position;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (bottom > position.pixels + position.viewportDimension) {
      _scroll.jumpTo(bottom - position.viewportDimension);
    }
  }

  void _activate(_Row row) {
    switch (row) {
      case _SectionRow():
        return;
      case _CategoryRow():
        _toggle(row);
      case _ChoiceRow(:final choice):
        Navigator.of(context).pop(
          GraphNode(id: newGraphId(), type: choice.type, data: choice.data),
        );
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
    },
    child: Semantics(
      scopesRoute: true,
      namesRoute: true,
      label: 'Add node',
      explicitChildNodes: true,
      child: Material(
        color: const Color(0xff181b22),
        elevation: 18,
        shadowColor: Colors.black,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: const BorderSide(color: Color(0xff3a4157)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
              child: TextField(
                key: const ValueKey('graph-node-search'),
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search nodes and plugins',
                  prefixIcon: Icon(Icons.search, size: 18),
                ),
                onChanged: _search,
                // Keeps focus in the field when Enter only opens a category.
                onEditingComplete: () {
                  final index = _highlighted;
                  if (index != null && index < _rows.length) {
                    _activate(_rows[index]);
                  }
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final filter in AutomationNodeFilter.values)
                    _GroupTab(
                      label: filter.label,
                      color: filter.color,
                      selected: _filter == filter,
                      onTap: () => _selectFilter(filter),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Divider(),
            Expanded(
              child: _rows.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching nodes',
                        style: TextStyle(color: ShowRunnerColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      itemExtent: _rowHeight,
                      itemCount: _rows.length,
                      itemBuilder: (context, index) => _buildRow(index),
                    ),
            ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              child: Text(
                '↑ ↓ to move   ·   Enter to add   ·   Esc to close',
                style: TextStyle(
                  color: ShowRunnerColors.textMuted,
                  fontSize: 11.5,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildRow(int index) {
    final row = _rows[index];
    final highlighted = index == _highlighted;
    return switch (row) {
      _SectionRow(:final label, :final color, :final indent) => Align(
        alignment: Alignment.bottomLeft,
        child: Padding(
          padding: EdgeInsets.fromLTRB(8 + indent, 0, 8, 6),
          child: Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
      _CategoryRow(:final choices, :final expanded) => _PickerRow(
        key: ValueKey('graph-node-category:${row.key}'),
        highlighted: highlighted,
        onTap: () => _activate(row),
        leading: _tile(choices.first, 24),
        title: choices.first.category,
        titleWeight: FontWeight.w600,
        trailing: [
          Text(
            '${choices.length}',
            style: const TextStyle(
              color: ShowRunnerColors.textMuted,
              fontSize: 12,
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            expanded ? Icons.keyboard_arrow_down : Icons.chevron_right,
            size: 17,
            color: ShowRunnerColors.textMuted,
          ),
        ],
      ),
      _ChoiceRow(:final choice, :final searching) => _PickerRow(
        key: ValueKey('graph-node-choice:${choice.key}'),
        highlighted: highlighted,
        onTap: () => _activate(row),
        indent: searching ? 0 : 22,
        leading: searching
            ? _tile(choice, 24)
            : Icon(
                choice.group == AutomationNodeGroup.trigger
                    ? Icons.bolt
                    : choice.group == AutomationNodeGroup.action
                    ? Icons.play_arrow
                    : automationFlowIcon(choice.type),
                size: 16,
                color: choice.group.color,
              ),
        title: choice.label,
        trailing: [
          if (searching) ...[
            Flexible(
              child: Text(
                choice.category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ShowRunnerColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _GroupBadge(choice.group),
          ],
        ],
      ),
    };
  }

  Widget _tile(_Choice choice, double size) => switch (choice.builtIn) {
    final category? => PluginIconTile.icon(
      automationCategoryIcon(category),
      color: Color(category.color),
      size: size,
    ),
    null => PluginIconTile.plugin(choice.pluginId!, size: size),
  };
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    super.key,
    required this.highlighted,
    required this.onTap,
    required this.leading,
    required this.title,
    this.titleWeight = FontWeight.w500,
    this.indent = 0,
    this.trailing = const [],
  });
  final bool highlighted;
  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final FontWeight titleWeight;
  final double indent;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 1),
    child: Material(
      color: highlighted ? ShowRunnerColors.accentSoft : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: BorderSide(
          color: highlighted ? ShowRunnerColors.accent : Colors.transparent,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        canRequestFocus: false,
        mouseCursor: SystemMouseCursors.click,
        hoverColor: ShowRunnerColors.accentSoft,
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.only(left: 8 + indent, right: 8),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xffe4e8f2),
                    fontSize: 13.5,
                    fontWeight: titleWeight,
                  ),
                ),
              ),
              if (trailing.isNotEmpty) const SizedBox(width: 8),
              ...trailing,
            ],
          ),
        ),
      ),
    ),
  );
}

class _GroupBadge extends StatelessWidget {
  const _GroupBadge(this.group);
  final AutomationNodeGroup group;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: group.color.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      group.label,
      style: TextStyle(
        color: group.color,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _GroupTab extends StatelessWidget {
  const _GroupTab({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? color.withValues(alpha: .18) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(5),
        side: BorderSide(
          color: selected
              ? color.withValues(alpha: .6)
              : const Color(0xff32384a),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        canRequestFocus: false,
        mouseCursor: SystemMouseCursors.click,
        hoverColor: ShowRunnerColors.rowHover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? color : const Color(0xffb4bbcc),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    ),
  );
}
