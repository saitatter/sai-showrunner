import 'package:material_ui/material_ui.dart';

import '../../design_system/tokens/tokens.dart';
import '../plugins/metadata.dart';
import '../plugins/plugin_icon_tile.dart';
import 'starters.dart';

typedef NewAutomationSelection = ({String name, AutomationStarter? starter});

class NewAutomationDialog extends StatefulWidget {
  const NewAutomationDialog({
    super.key,
    required this.starterOnly,
    required this.pluginName,
  });

  final bool starterOnly;

  /// Resolves the display name of the plugin a template belongs to.
  final String Function(String pluginId) pluginName;

  @override
  State<NewAutomationDialog> createState() => _NewAutomationDialogState();
}

class _NewAutomationDialogState extends State<NewAutomationDialog> {
  static const _defaultName = 'New Automation';

  late final _nameController = TextEditingController(text: _defaultName);
  final _starters = defaultAutomationStarters();
  late final Map<String, List<AutomationStarter>> _byPlugin = _group();
  AutomationStarter? _starter;
  String? _pluginId;

  Map<String, List<AutomationStarter>> _group() {
    final groups = <String, List<AutomationStarter>>{};
    for (final starter in _starters) {
      (groups[starter.pluginId] ??= []).add(starter);
    }
    final ids = groups.keys.toList()
      ..sort((a, b) => _pluginName(a).compareTo(_pluginName(b)));
    return {for (final id in ids) id: groups[id]!};
  }

  String _pluginName(String id) => id == AutomationStarter.hostPluginId
      ? 'ShowRunner'
      : widget.pluginName(id);

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _canCreate =>
      _nameController.text.trim().isNotEmpty &&
      (!widget.starterOnly || _starter != null);

  void _select(AutomationStarter? starter) => setState(() {
    // Follow the template name until the user types their own.
    final previous = _starter?.name ?? _defaultName;
    if (_nameController.text == previous) {
      _nameController.text = starter?.name ?? _defaultName;
    }
    _starter = starter;
  });

  void _create() {
    if (!_canCreate) return;
    Navigator.of(context).pop<NewAutomationSelection>((
      name: _nameController.text.trim(),
      starter: _starter,
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.starterOnly ? 'New automation from starter' : 'New automation',
    ),
    contentPadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    content: SizedBox(
      width: 780,
      height: 520,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Leaves room for the floating label above the outline.
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Automation name'),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _create(),
            ),
          ),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(width: 196, child: _categories()),
                const VerticalDivider(width: 25),
                Expanded(child: _templates()),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _canCreate ? _create : null,
        child: const Text('Create'),
      ),
    ],
  );

  Widget _categories() => ListView(
    children: [
      _CategoryRow(
        key: const ValueKey('automation-category:all'),
        leading: const PluginIconTile.icon(
          Icons.apps,
          color: ShowRunnerColors.accentText,
          size: 24,
        ),
        title: 'All templates',
        count: _starters.length,
        selected: _pluginId == null,
        onTap: () => setState(() => _pluginId = null),
      ),
      for (final entry in _byPlugin.entries)
        _CategoryRow(
          key: ValueKey('automation-category:${entry.key}'),
          leading: PluginIconTile.plugin(entry.key, size: 24),
          title: _pluginName(entry.key),
          count: entry.value.length,
          selected: _pluginId == entry.key,
          onTap: () => setState(() => _pluginId = entry.key),
        ),
    ],
  );

  Widget _templates() => ListView(
    key: ValueKey('automation-templates:$_pluginId'),
    children: [
      if (!widget.starterOnly)
        _TemplateCard(
          key: const ValueKey('automation-starter:blank'),
          leading: const PluginIconTile.icon(
            Icons.add,
            color: ShowRunnerColors.accentText,
            size: 34,
          ),
          title: 'Blank graph',
          description: 'Start with an empty automation.',
          selected: _starter == null,
          onTap: () => _select(null),
        ),
      for (final entry in _byPlugin.entries)
        if (_pluginId == null || _pluginId == entry.key) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 10, 2, 8),
            child: Text(
              _pluginName(entry.key),
              style: const TextStyle(
                color: ShowRunnerColors.textMuted,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final starter in entry.value)
            _TemplateCard(
              key: ValueKey('automation-starter:${starter.id}'),
              leading: PluginIconTile.plugin(starter.pluginId, size: 34),
              title: starter.name,
              description: starter.description,
              // The owning plugin is already the leading icon.
              alsoUses: [
                for (final id in starter.usedPluginIds)
                  if (id != starter.pluginId) (id, _pluginName(id)),
              ],
              selected: _starter?.id == starter.id,
              onTap: () => _select(starter),
            ),
        ],
    ],
  );
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({
    super.key,
    required this.leading,
    required this.title,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final Widget leading;
  final String title;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 2),
    child: Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? ShowRunnerColors.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          hoverColor: ShowRunnerColors.rowHover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? Colors.white : const Color(0xffd3d8e4),
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                Text(
                  '$count',
                  style: const TextStyle(
                    color: ShowRunnerColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    super.key,
    required this.leading,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
    this.alsoUses = const [],
  });

  final Widget leading;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;
  final List<(String id, String name)> alsoUses;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Material(
        color: selected
            ? ShowRunnerColors.accentSoft
            : ShowRunnerColors.panelHeader,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: BorderSide(
            color: selected
                ? ShowRunnerColors.accentHover
                : ShowRunnerColors.panelBorder,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          mouseCursor: SystemMouseCursors.click,
          hoverColor: ShowRunnerColors.rowHover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: const TextStyle(
                          color: Color(0xffa7afc2),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                for (final (id, name) in alsoUses)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Tooltip(
                      message: 'Also uses $name',
                      child: pluginIconWidgetFor(
                        id,
                        size: 16,
                        color: pluginColorFor(id),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
