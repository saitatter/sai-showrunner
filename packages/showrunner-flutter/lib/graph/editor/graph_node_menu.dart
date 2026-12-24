import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../design_system/tokens/tokens.dart';
import 'graph_editor_adapter.dart';
import 'graph_node_choice.dart';

/// Opens the node menu at [anchor] (global coordinates), or centred without one.
Future<GraphNode?> showGraphNodeMenu(
  BuildContext context, {
  required GraphEditorAdapter adapter,
  Offset? anchor,
  GraphNodeFilter? initialFilter,
}) => showDialog<GraphNode>(
  context: context,
  barrierColor: const Color(0x33000000),
  builder: (context) => CustomSingleChildLayout(
    delegate: _MenuLayout(anchor),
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
            Expanded(
              child: GraphNodeList(
                adapter: adapter,
                initialFilter: initialFilter,
                autofocus: true,
                onSelected: Navigator.of(context).pop,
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
  ),
);

class _MenuLayout extends SingleChildLayoutDelegate {
  const _MenuLayout(this.anchor);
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
  bool shouldRelayout(_MenuLayout old) => old.anchor != anchor;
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
  const _CategoryRow(this.category, this.choices, this.expanded);
  final GraphNodeCategory category;
  final List<GraphNodeChoice> choices;
  final bool expanded;
}

final class _ChoiceRow extends _Row {
  const _ChoiceRow(this.choice, {required this.searching});
  final GraphNodeChoice choice;
  final bool searching;
}

/// Nodes by category, or the closest matches while searching. Used by the node
/// menu and by editors that keep the list open next to the canvas.
class GraphNodeList extends StatefulWidget {
  const GraphNodeList({
    super.key,
    required this.adapter,
    required this.onSelected,
    this.initialFilter,
    this.autofocus = false,
  });
  final GraphEditorAdapter adapter;
  final ValueChanged<GraphNode> onSelected;
  final GraphNodeFilter? initialFilter;
  final bool autofocus;
  @override
  State<GraphNodeList> createState() => _GraphNodeListState();
}

class _GraphNodeListState extends State<GraphNodeList> {
  static const _rowHeight = 36.0;

  final _scroll = ScrollController();
  late final List<GraphNodeChoice> _choices = widget.adapter.nodeChoices();
  late final List<GraphNodeFilter> _filters = widget.adapter.nodeFilters;
  final _expanded = <String>{};
  late GraphNodeFilter? _filter = widget.initialFilter ?? _filters.firstOrNull;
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

  /// Lower is a closer match; null means the choice does not match.
  static int? _rank(GraphNodeChoice choice, String query) {
    final label = choice.label.toLowerCase();
    if (label == query) return 0;
    if (label.startsWith(query)) return 1;
    if (label.contains(' $query')) return 2;
    if (label.contains(query)) return 3;
    final all =
        '$label ${choice.category.label} ${choice.kind?.label ?? ''} '
                '${choice.keywords}'
            .toLowerCase();
    return query.split(RegExp(r'\s+')).every(all.contains) ? 4 : null;
  }

  List<_Row> _buildRows() {
    final query = _query.trim().toLowerCase();
    final filter = _filter;
    final visible = filter == null ? _choices : _choices.where(filter.matches);
    if (query.isNotEmpty) {
      final matches = [
        for (final choice in visible)
          if (_rank(choice, query) case final rank?) (rank, choice),
      ];
      // Stable within a rank, so equal matches keep their order.
      return [
        for (var rank = 0; rank <= 4; rank++)
          for (final (score, choice) in matches)
            if (score == rank) _ChoiceRow(choice, searching: true),
      ];
    }
    final categories = <String, (GraphNodeCategory, List<GraphNodeChoice>)>{};
    for (final choice in visible) {
      (categories[choice.category.key] ??= (
        choice.category,
        [],
      )).$2.add(choice);
    }
    final sorted = categories.values.indexed.toList()
      ..sort((a, b) {
        final (left, right) = (a.$2.$1, b.$2.$1);
        final section = (left.section?.order ?? 0).compareTo(
          right.section?.order ?? 0,
        );
        if (section != 0) return section;
        final order = left.order.compareTo(right.order);
        return order != 0 ? order : a.$1.compareTo(b.$1);
      });
    final rows = <_Row>[];
    String? heading;
    for (final (_, (category, choices)) in sorted) {
      final section = category.section;
      if (section != null && section.label != heading) {
        heading = section.label;
        rows.add(_SectionRow(section.label, section.color));
      }
      final expanded = _expanded.contains(category.key);
      rows.add(_CategoryRow(category, choices, expanded));
      if (!expanded) continue;
      final kinds = {for (final choice in choices) choice.kind}.toList()
        ..sort((a, b) => (a?.index ?? 0).compareTo(b?.index ?? 0));
      for (final kind in kinds) {
        if (category.splitKinds && kind != null && kinds.length > 1) {
          rows.add(_SectionRow(kind.pluralLabel, kind.color, indent: 22));
        }
        rows.addAll([
          for (final choice in choices)
            if (choice.kind == kind) _ChoiceRow(choice, searching: false),
        ]);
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

  void _selectFilter(GraphNodeFilter filter) => setState(() {
    _filter = filter;
    _rows = _buildRows();
    _highlighted = _query.trim().isEmpty || _rows.isEmpty ? null : 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  void _toggle(_CategoryRow row) => setState(() {
    final key = row.category.key;
    if (!_expanded.remove(key)) _expanded.add(key);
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
        widget.onSelected(choice.create());
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          child: TextField(
            key: const ValueKey('graph-node-search'),
            autofocus: widget.autofocus,
            decoration: InputDecoration(
              hintText: widget.adapter.nodeSearchHint,
              prefixIcon: const Icon(Icons.search, size: 18),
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
        if (_filters.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final filter in _filters)
                  _FilterTab(
                    label: filter.label,
                    color: filter.color,
                    selected: _filter == filter,
                    onTap: () => _selectFilter(filter),
                  ),
              ],
            ),
          ),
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
      ],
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
      _CategoryRow(:final category, :final choices, :final expanded) =>
        _MenuRow(
          key: ValueKey('graph-node-category:${category.key}'),
          highlighted: highlighted,
          onTap: () => _activate(row),
          leading: category.icon(24),
          title: category.label,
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
      _ChoiceRow(:final choice, :final searching) => _MenuRow(
        key: ValueKey('graph-node-choice:${choice.key}'),
        highlighted: highlighted,
        onTap: () => _activate(row),
        indent: searching ? 0 : 22,
        leading: searching
            ? choice.category.icon(24)
            : Icon(choice.icon, size: 16, color: choice.color),
        title: choice.label,
        trailing: [
          if (searching) ...[
            Flexible(
              child: Text(
                choice.category.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ShowRunnerColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ),
            if (choice.kind case final kind?) ...[
              const SizedBox(width: 8),
              _KindBadge(kind),
            ],
          ],
        ],
      ),
    };
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({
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

class _KindBadge extends StatelessWidget {
  const _KindBadge(this.kind);
  final GraphNodeKind kind;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: kind.color.withValues(alpha: .16),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Text(
      kind.label,
      style: TextStyle(
        color: kind.color,
        fontSize: 11,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _FilterTab extends StatelessWidget {
  const _FilterTab({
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
