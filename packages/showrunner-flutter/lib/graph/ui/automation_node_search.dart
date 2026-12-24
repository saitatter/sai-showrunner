import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:sai_nodes_core/sai_nodes_core.dart';
import '../../design_system/tokens/tokens.dart';
import '../controller/automation_editor_controller.dart';
import 'automation_node_labels.dart';
import 'automation_node_style.dart';

/// Finds a node by what the canvas shows: its name, integration and values.
/// Returns the ids of its space and of the node itself.
Future<(String, String)?> showAutomationNodeSearch(
  BuildContext context,
  AutomationEditorController editor,
) => showDialog<(String, String)>(
  context: context,
  builder: (context) => _NodeSearchDialog(editor: editor),
);

final class _Entry {
  _Entry(AutomationEditorController editor, this.space, this.node)
    : title = editor.nodeTitle(space, node),
      origin = editor.nodeOrigin(node.type),
      spaceName = editor.spaceName(space.id),
      values = _texts(node.data['config'] ?? node.data).toList();
  final GraphSpace space;
  final GraphNode node;
  final String title, origin, spaceName;
  final List<String> values;

  static Iterable<String> _texts(Object? value) sync* {
    switch (value) {
      case Map():
        yield* value.values.expand(_texts);
      case Iterable():
        yield* value.expand(_texts);
      case String() || num():
        if ('$value'.trim().isNotEmpty) yield '$value'.trim();
    }
  }

  /// Lower is a closer match; a match in a setting also names its value.
  (int, String?)? match(String query) {
    final name = title.toLowerCase();
    if (name.startsWith(query)) return (0, null);
    if (name.contains(query)) return (1, null);
    if ('$name $origin $spaceName'.toLowerCase().contains(query)) {
      return (2, null);
    }
    for (final value in values) {
      if (value.toLowerCase().contains(query)) return (3, value);
    }
    return null;
  }
}

class _NodeSearchDialog extends StatefulWidget {
  const _NodeSearchDialog({required this.editor});
  final AutomationEditorController editor;
  @override
  State<_NodeSearchDialog> createState() => _NodeSearchDialogState();
}

class _NodeSearchDialogState extends State<_NodeSearchDialog> {
  static const _rowHeight = 52.0;
  final _scroll = ScrollController();
  late final List<_Entry> _entries = [
    for (final space in widget.editor.document.graph.spaces.values)
      for (final node in space.nodes.values) _Entry(widget.editor, space, node),
  ];
  late List<(_Entry, String?)> _matches = _find('');
  int _highlighted = 0;

  List<(_Entry, String?)> _find(String text) {
    final query = text.trim().toLowerCase();
    final found = [
      for (final entry in _entries)
        if (entry.match(query) case (final rank, final value))
          (rank, entry, value),
    ];
    return [
      for (var rank = 0; rank <= 3; rank++)
        for (final (score, entry, value) in found)
          if (score == rank) (entry, value),
    ];
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(int step) {
    if (_matches.isEmpty) return;
    setState(() {
      _highlighted = (_highlighted + step).clamp(0, _matches.length - 1);
    });
    if (!_scroll.hasClients) return;
    final top = _highlighted * _rowHeight, position = _scroll.position;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (top + _rowHeight >
        position.pixels + position.viewportDimension) {
      _scroll.jumpTo(top + _rowHeight - position.viewportDimension);
    }
  }

  void _select(int index) {
    final (entry, _) = _matches[index];
    Navigator.pop(context, (entry.space.id, entry.node.id));
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
    },
    child: AlertDialog(
      title: const Text('Find in graph'),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      content: SizedBox(
        width: 480,
        height: math.min(420, MediaQuery.sizeOf(context).height * .6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Search graph nodes',
                prefixIcon: Icon(Icons.search, size: 18),
              ),
              onChanged: (value) => setState(() {
                _matches = _find(value);
                _highlighted = 0;
                if (_scroll.hasClients) _scroll.jumpTo(0);
              }),
              onSubmitted: (_) {
                if (_matches.isNotEmpty) _select(_highlighted);
              },
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _matches.isEmpty
                  ? const Center(
                      child: Text(
                        'No matching nodes',
                        style: TextStyle(color: ShowRunnerColors.textMuted),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      itemExtent: _rowHeight,
                      itemCount: _matches.length,
                      itemBuilder: _row,
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  Widget _row(BuildContext context, int index) {
    final (entry, value) = _matches[index];
    const muted = TextStyle(color: ShowRunnerColors.textMuted, fontSize: 12);
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        dense: true,
        selected: index == _highlighted,
        selectedTileColor: ShowRunnerColors.accentSoft,
        selectedColor: ShowRunnerColors.text,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10),
        horizontalTitleGap: 10,
        minLeadingWidth: 0,
        minVerticalPadding: 0,
        minTileHeight: _rowHeight,
        titleAlignment: ListTileTitleAlignment.center,
        leading: automationNodeIcon(
          entry.node.type,
          color: AutomationNodeGroup.of(entry.node.type).color,
          size: 26,
        ),
        title: Text(
          entry.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          value == null ? entry.origin : '${entry.origin} · “$value”',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: muted,
        ),
        // Where a node lives only matters when there is more than one place.
        trailing: widget.editor.document.graph.spaces.length < 2
            ? null
            : ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 140),
                child: Text(
                  entry.spaceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: muted,
                ),
              ),
        onTap: () => _select(index),
      ),
    );
  }
}
