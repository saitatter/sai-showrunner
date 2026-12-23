import 'package:material_ui/material_ui.dart';

import '../../runtime/chat/command_manager.dart';
import 'backup_panel.dart';
import '../../plugins/registry/plugin_registry.dart';
import '../../services/showrunner_data_service.dart';
import '../plugins/metadata.dart';
import 'interface_preferences.dart';
import 'plugin_preferences_panel.dart';
import '../../design_system/controls/controls.dart';

class SettingsWorkspace extends StatefulWidget {
  const SettingsWorkspace({
    super.key,
    required this.preferences,
    required this.registryFuture,
    required this.dataService,
    this.commands,
    this.onProjectImported,
    this.onRestartRequested,
  });

  final ChatCommandManager? commands;
  final VoidCallback? onProjectImported;
  final Future<bool> Function()? onRestartRequested;
  final FlutterInterfacePreferences preferences;
  final Future<DartPluginRegistry> registryFuture;
  final ShowRunnerDataService dataService;

  @override
  State<SettingsWorkspace> createState() => _SettingsWorkspaceState();
}

class _SettingsWorkspaceState extends State<SettingsWorkspace> {
  static const _sectionInterface = '__interface__';
  static const _sectionAll = '__all__';
  static const _sectionBackup = '__backup__';

  final _filterController = TextEditingController();
  String _selectedSection = _sectionInterface;
  String _filter = '';
  Object? _error;

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _setValue(String key, bool value) async {
    setState(() => _error = null);
    try {
      await widget.preferences.setValue(key, value);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _reset() async {
    setState(() => _error = null);
    try {
      await widget.preferences.reset();
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _setWindowCloseBehavior(WindowCloseBehavior behavior) async {
    setState(() => _error = null);
    try {
      await widget.preferences.setWindowCloseBehavior(behavior);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _enableAll() async {
    setState(() => _error = null);
    try {
      final registry = await widget.registryFuture;
      await widget.preferences.enableAllPlugins(registry);
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.preferences,
    builder: (context, child) {
      final filter = _filter.trim().toLowerCase();
      final definitions = _filteredInterfaceDefinitions(filter);
      return Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xff242834))),
            ),
            child: Row(
              children: [
                Text(
                  'Settings',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: const Color(0xfff4f6fb),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: TextField(
                      controller: _filterController,
                      decoration: InputDecoration(
                        hintText: 'Search all settings...',
                        prefixIcon: const Icon(Icons.search, size: 18),
                        suffixIcon: _filter.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close, size: 16),
                                onPressed: () {
                                  _filterController.clear();
                                  setState(() => _filter = '');
                                },
                              ),
                      ),
                      onChanged: (value) {
                        setState(() {
                          _filter = value;
                          if (value.trim().isNotEmpty) {
                            _selectedSection = _sectionAll;
                          }
                        });
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  onPressed: widget.preferences.isSaving ? null : _reset,
                  icon: const Icon(Icons.restore, size: 16),
                  label: const Text('Reset interface'),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: widget.preferences.isSaving ? null : _enableAll,
                  icon: const Icon(Icons.power_settings_new, size: 16),
                  label: const Text('Enable all plugins'),
                ),
              ],
            ),
          ),
          if (_error != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              color: Theme.of(context).colorScheme.errorContainer,
              child: const Row(
                children: [
                  Icon(Icons.error_outline, size: 18),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Settings could not be updated. Check storage access and retry.',
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 230,
                  child: _buildCategoryRail(context, filter),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _buildDetailPane(context, filter, definitions)),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _buildCategoryRail(BuildContext context, String filter) =>
      FutureBuilder<DartPluginRegistry>(
        future: widget.registryFuture,
        builder: (context, snapshot) {
          final pluginsWithSettings =
              (snapshot.data?.plugins ?? const <DartPluginManifest>[])
                  .where((plugin) => plugin.settings.isNotEmpty)
                  .where(
                    (plugin) =>
                        filter.isEmpty ||
                        plugin.name.toLowerCase().contains(filter) ||
                        plugin.settings.any(
                          (s) => '${s.displayName} ${s.id.value}'
                              .toLowerCase()
                              .contains(filter),
                        ),
                  )
                  .toList();
          return Container(
            color: const Color(0xff13151b),
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              children: [
                const _RailHeading('GENERAL'),
                _SettingsRailItem(
                  icon: const Icon(Icons.tune, size: 17),
                  label: 'Interface',
                  selected: _selectedSection == _sectionInterface,
                  onTap: () =>
                      setState(() => _selectedSection = _sectionInterface),
                ),
                _SettingsRailItem(
                  icon: const Icon(Icons.view_list_outlined, size: 17),
                  label: 'All settings',
                  selected: _selectedSection == _sectionAll,
                  onTap: () => setState(() => _selectedSection = _sectionAll),
                ),
                _SettingsRailItem(
                  icon: const Icon(Icons.archive_outlined, size: 17),
                  label: 'Backup & sharing',
                  selected: _selectedSection == _sectionBackup,
                  onTap: () =>
                      setState(() => _selectedSection = _sectionBackup),
                ),
                if (pluginsWithSettings.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const _RailHeading('PLUGINS'),
                  for (final plugin in pluginsWithSettings)
                    _SettingsRailItem(
                      icon: pluginIconWidgetFor(
                        plugin.id.value,
                        size: 16,
                        color: pluginColorFor(plugin.id.value),
                      ),
                      label: plugin.name,
                      badge: '${plugin.settings.length}',
                      selected: _selectedSection == plugin.id.value,
                      onTap: () =>
                          setState(() => _selectedSection = plugin.id.value),
                    ),
                ],
              ],
            ),
          );
        },
      );

  Widget _buildDetailPane(
    BuildContext context,
    String filter,
    List<InterfacePreferenceDefinition> definitions,
  ) {
    if (_selectedSection == _sectionInterface) {
      return _detailScroll([
        _buildInterfaceSection(context, interfacePreferenceDefinitions),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Divider(height: 1),
        ),
        _buildCloseBehaviorSection(context),
      ]);
    }
    if (_selectedSection == _sectionBackup) {
      return _detailScroll([
        BackupPanel(
          dataService: widget.dataService,
          commands: widget.commands,
          onImported: widget.onProjectImported,
          onRestartRequested: widget.onRestartRequested,
        ),
      ]);
    }
    if (_selectedSection == _sectionAll) {
      final closeMatches =
          filter.isEmpty ||
          'when closing showrunner system tray exits close behavior'.contains(
            filter,
          );
      return _detailScroll([
        if (definitions.isNotEmpty) ...[
          _buildInterfaceSection(context, definitions),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Divider(height: 1),
          ),
        ],
        if (closeMatches) ...[
          _buildCloseBehaviorSection(context),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Divider(height: 1),
          ),
        ],
        PluginPreferencesPanel(
          dataService: widget.dataService,
          registryFuture: widget.registryFuture,
          filter: filter,
        ),
      ]);
    }
    return _detailScroll([
      PluginPreferencesPanel(
        dataService: widget.dataService,
        registryFuture: widget.registryFuture,
        filter: filter,
        selectedPluginId: _selectedSection,
      ),
    ]);
  }

  Widget _detailScroll(List<Widget> children) => ListView(
    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ],
  );

  List<InterfacePreferenceDefinition> _filteredInterfaceDefinitions(
    String filter,
  ) => interfacePreferenceDefinitions.where((definition) {
    return filter.isEmpty ||
        '${definition.title} ${definition.description}'.toLowerCase().contains(
          filter,
        );
  }).toList();

  Widget _buildInterfaceSection(
    BuildContext context,
    List<InterfacePreferenceDefinition> definitions,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Interface',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: const Color(0xfff4f6fb),
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 4),
      const Text(
        'Control the layout and integration catalog.',
        style: TextStyle(color: Color(0xff9aa3ba), fontSize: 13),
      ),
      const SizedBox(height: 12),
      const Divider(height: 1),
      for (final definition in definitions) ...[
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          title: Text(definition.title),
          subtitle: Text(
            definition.description,
            style: const TextStyle(color: Color(0xff9aa3ba), fontSize: 13),
          ),
          value: widget.preferences.value(definition.key),
          onChanged: widget.preferences.isSaving
              ? null
              : (value) => _setValue(definition.key, value),
        ),
        const Divider(height: 1),
      ],
    ],
  );

  Widget _buildCloseBehaviorSection(BuildContext context) => Row(
    children: [
      const Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'When closing ShowRunner',
              style: TextStyle(
                color: Color(0xfff4f6fb),
                fontWeight: FontWeight.w500,
                fontSize: 15,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'Choose whether closing hides ShowRunner in the system tray or exits it.',
              style: TextStyle(color: Color(0xff9aa3ba), fontSize: 13),
            ),
          ],
        ),
      ),
      const SizedBox(width: 16),
      SrDropdown<WindowCloseBehavior>(
        value: widget.preferences.windowCloseBehavior,
        onChanged: widget.preferences.isSaving
            ? null
            : (behavior) {
                if (behavior != null) _setWindowCloseBehavior(behavior);
              },
        items: [
          for (final behavior in WindowCloseBehavior.values)
            DropdownMenuItem(
              value: behavior,
              child: Text(_windowCloseBehaviorLabel(behavior)),
            ),
        ],
      ),
    ],
  );
}

class _RailHeading extends StatelessWidget {
  const _RailHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 10, bottom: 6),
    child: Text(
      title,
      style: const TextStyle(
        color: Color(0xff7f88a0),
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    ),
  );
}

class _SettingsRailItem extends StatefulWidget {
  const _SettingsRailItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final Widget icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  State<_SettingsRailItem> createState() => _SettingsRailItemState();
}

class _SettingsRailItemState extends State<_SettingsRailItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: GestureDetector(
      onTap: widget.onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: widget.selected
              ? const Color(0x2e6b5ce7)
              : _hovered
              ? const Color(0xff1e222e)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            widget.icon,
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                widget.label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: widget.selected
                      ? const Color(0xfff4f6fb)
                      : const Color(0xffc9d0e2),
                  fontWeight: widget.selected
                      ? FontWeight.w600
                      : FontWeight.w400,
                  fontSize: 13.5,
                ),
              ),
            ),
            if (widget.badge != null)
              Text(
                widget.badge!,
                style: const TextStyle(color: Color(0xff7f88a0), fontSize: 11),
              ),
          ],
        ),
      ),
    ),
  );
}

String _windowCloseBehaviorLabel(WindowCloseBehavior behavior) =>
    switch (behavior) {
      WindowCloseBehavior.ask => 'Ask every time',
      WindowCloseBehavior.hideToTray => 'Always hide to tray',
      WindowCloseBehavior.alwaysClose => 'Always close',
    };
