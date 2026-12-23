import '../../../persistence/document_revision.dart';
import '../../../components/data_inputs/numeric_input_formatter.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../registry/plugin_registry.dart';
import '../../../services/provider_settings_validator.dart';
import '../../../services/showrunner_data_service.dart';
import '../../../runtime/expression.dart';
import '../catalog_runtime.dart';
import 'obs_workspace_dialogs.dart';
import '../../../design_system/controls/controls.dart';

export 'obs_workspace_dialogs.dart' show obsInputSettingsSchemaForKind;

class ObsWorkspace extends StatefulWidget {
  const ObsWorkspace({
    super.key,
    required this.dataService,
    required this.registryFuture,
    this.catalogService,
    this.settingsFuture,
  });

  final ShowRunnerDataService dataService;
  final Future<DartPluginRegistry> registryFuture;
  final ObsCatalogService? catalogService;
  final Future<Map<String, dynamic>>? settingsFuture;

  @override
  State<ObsWorkspace> createState() => _ObsWorkspaceState();
}

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : const {};

double _number(Object? value, [double fallback = 0]) =>
    value is num ? value.toDouble() : double.tryParse('$value') ?? fallback;

class _ObsWorkspaceState extends State<ObsWorkspace> {
  bool _busy = false;
  bool? _healthy;
  Object? _error;
  ObsSceneCatalog? _catalog;
  Object? _catalogError;
  bool _catalogLoading = false;
  String? _selectedScene;
  bool _settingsLoading = true;
  bool _settingsSaving = false;
  Object? _settingsError;
  Map<String, dynamic> _loadedSettings = {};
  DocumentRevision? _settingsRevision;
  final _hostController = TextEditingController();
  final _portController = TextEditingController();
  final _passwordController = TextEditingController();
  final _sceneController = TextEditingController();
  final _browserSourceController = TextEditingController();
  final _browserUrlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSettings();
    unawaited(_refreshCatalog());
  }

  Future<void> _loadSettings() async {
    try {
      final settings =
          await (widget.settingsFuture ??
              widget.dataService.loadPluginSettings('obs'));
      _loadedSettings = Map.from(settings);
      _settingsRevision = DocumentRevision.of(settings);
      _hostController.text = settings['host']?.toString() ?? '127.0.0.1';
      _portController.text = settings['port']?.toString() ?? '4455';
      _passwordController.text = settings['password']?.toString() ?? '';
    } catch (error) {
      _settingsError = error;
    }
    if (mounted) setState(() => _settingsLoading = false);
  }

  Future<void> _saveSettings() async {
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    final password = _passwordController.text;
    final settings = <String, dynamic>{
      'host': host,
      'port': port,
      if (password.isNotEmpty) 'password': password,
    };
    final validation = validateProviderSettings('obs', settings);
    if (!validation.isValid) {
      setState(
        () => _settingsError = ArgumentError(validation.errors.join(' ')),
      );
      return;
    }
    setState(() {
      _settingsSaving = true;
      _settingsError = null;
    });
    try {
      await widget.dataService.updatePluginSettings(
        'obs',
        settings,
        expectedRevision: _settingsRevision,
      );
      _loadedSettings = {..._loadedSettings, ...settings};
      _settingsRevision = DocumentRevision.of(_loadedSettings);
    } catch (error) {
      _settingsError = error;
    }
    if (mounted) setState(() => _settingsSaving = false);
  }

  Future<void> _checkConnection() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _healthy = await widget.registryFuture.then((registry) {
        return registry.checkHealthId(const PluginId('obs'));
      });
    } catch (error) {
      _healthy = false;
      _error = error;
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _refreshCatalog() async {
    setState(() {
      _catalogLoading = true;
      _catalogError = null;
    });
    try {
      final catalog =
          await (widget.catalogService ??
                  ObsCatalogService(dataService: widget.dataService))
              .load();
      if (mounted) {
        setState(() {
          _catalog = catalog;
          _selectedScene = catalog.scenes.contains(_selectedScene)
              ? _selectedScene
              : catalog.currentProgramScene ?? catalog.scenes.firstOrNull;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _catalogError = error);
    } finally {
      if (mounted) setState(() => _catalogLoading = false);
    }
  }

  Future<void> _setSceneItemEnabled(ObsSceneItem item, bool enabled) async {
    final scene = _selectedScene;
    if (scene == null) return;
    await _invoke('source', {
      'scene': scene,
      'source': item.id,
      'enabled': enabled,
    });
    await _refreshCatalog();
  }

  Future<void> _editTransform(ObsSceneItem item) async {
    final transform = item.transform;
    final position = _map(transform['position']);
    final scale = _map(transform['scale']);
    final values = await showDialog<RuntimeMap>(
      context: context,
      builder: (context) => ObsTransformDialog(
        sourceName: item.sourceName,
        positionX: _number(transform['positionX'] ?? position['x']),
        positionY: _number(transform['positionY'] ?? position['y']),
        scaleX: _number(transform['scaleX'] ?? scale['x'], 1),
        scaleY: _number(transform['scaleY'] ?? scale['y'], 1),
        rotation: _number(transform['rotation']),
      ),
    );
    final scene = _selectedScene;
    if (values == null || scene == null) return;
    await _invoke('transform', {
      'scene': scene,
      'source': item.id,
      'transform': values,
    });
    await _refreshCatalog();
  }

  Future<Object?> _editInputSettings(
    ObsSceneItem item,
    String inputKind,
  ) async {
    final response = await _invoke('getInputSettings', {
      'sourceName': item.sourceName,
    });
    if (!mounted || response is! Map) return null;
    final settings = _map(response['inputSettings']);
    final updated = await showDialog<RuntimeMap>(
      context: context,
      builder: (context) => ObsInputSettingsDialog(
        sourceName: item.sourceName,
        inputKind: inputKind,
        settings: settings,
      ),
    );
    if (updated == null) return null;
    await _invoke('setInputSettings', {
      'sourceName': item.sourceName,
      'inputSettings': updated,
    });
    await _refreshCatalog();
    return updated;
  }

  Future<void> _setFilterEnabled(
    ObsSceneItem item,
    ObsSourceFilter filter,
    bool enabled,
  ) async {
    await _invoke('filter', {
      'sourceName': item.sourceName,
      'filterName': filter.name,
      'filterEnabled': enabled,
    });
    await _refreshCatalog();
  }

  Future<Object?> _invoke(String actionId, Map<String, dynamic> config) async {
    Object? result;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final registry = await widget.registryFuture;
      result = await registry.invokeActionKey(
        ActionKey(plugin: const PluginId('obs'), action: ActionId(actionId)),
        config,
      );
      _healthy = true;
    } catch (error) {
      _error = error;
      _healthy = false;
    }
    if (mounted) setState(() => _busy = false);
    return result;
  }

  Widget _buildSceneCatalog(BuildContext context) {
    final catalog = _catalog;
    final scene = _selectedScene;
    final items = scene == null
        ? const <ObsSceneItem>[]
        : catalog?.itemsByScene[scene] ?? const <ObsSceneItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Scenes and sources',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Refresh scenes and sources',
              onPressed: _catalogLoading ? null : _refreshCatalog,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_catalogLoading)
          const LinearProgressIndicator()
        else if (catalog == null)
          Text('Unavailable: ${_catalogError ?? 'load the OBS catalog'}')
        else if (catalog.scenes.isEmpty)
          const Text('OBS returned no scenes.')
        else ...[
          SrDropdownField<String>(
            initialValue: scene,
            decoration: const InputDecoration(labelText: 'Scene'),
            items: [
              for (final value in catalog.scenes)
                DropdownMenuItem(value: value, child: Text(value)),
            ],
            onChanged: (value) => setState(() => _selectedScene = value),
          ),
          const SizedBox(height: 8),
          if (items.isEmpty)
            const Text('No sources in this scene.')
          else
            for (final item in items)
              Builder(
                builder: (context) {
                  final filters =
                      catalog.filtersBySource[item.sourceName] ??
                      const <ObsSourceFilter>[];
                  final inputKind = catalog.inputKindsByName[item.sourceName];
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(item.sourceName),
                        subtitle: Text(
                          'Scene item ${item.id}'
                          '${inputKind?.isNotEmpty == true ? ' · $inputKind' : ''}',
                        ),
                        leading: Switch(
                          value: item.enabled,
                          onChanged: _busy
                              ? null
                              : (enabled) =>
                                    _setSceneItemEnabled(item, enabled),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (inputKind != null)
                              IconButton(
                                tooltip: 'Edit input settings',
                                onPressed: _busy
                                    ? null
                                    : () => _editInputSettings(item, inputKind),
                                icon: const Icon(Icons.tune),
                              ),
                            IconButton(
                              tooltip: 'Edit transform',
                              onPressed: _busy
                                  ? null
                                  : () => _editTransform(item),
                              icon: const Icon(Icons.open_with),
                            ),
                          ],
                        ),
                      ),
                      if (filters.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(left: 56),
                          child: Column(
                            children: [
                              for (final filter in filters)
                                SwitchListTile(
                                  dense: true,
                                  contentPadding: EdgeInsets.zero,
                                  title: Text('Filter: ${filter.name}'),
                                  value: filter.enabled,
                                  onChanged: _busy
                                      ? null
                                      : (enabled) => _setFilterEnabled(
                                          item,
                                          filter,
                                          enabled,
                                        ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _passwordController.dispose();
    _sceneController.dispose();
    _browserSourceController.dispose();
    _browserUrlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text('OBS Studio', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 8),
      const Text(
        'Connection used by actions, overlays, and stream automation.',
      ),
      const SizedBox(height: 24),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Connection settings',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: _settingsLoading || _settingsSaving
                        ? null
                        : _saveSettings,
                    icon: _settingsSaving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save),
                    label: const Text('Save connection'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_settingsLoading)
                const Text('Loading connection settings...')
              else ...[
                TextField(
                  controller: _hostController,
                  decoration: const InputDecoration(labelText: 'Host'),
                  enabled: !_settingsSaving,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _portController,
                  decoration: const InputDecoration(labelText: 'Port'),
                  inputFormatters: const [NumericInputFormatter()],
                  keyboardType: TextInputType.number,
                  enabled: !_settingsSaving,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _passwordController,
                  decoration: const InputDecoration(labelText: 'Password'),
                  obscureText: true,
                  enabled: !_settingsSaving,
                ),
              ],
              if (_settingsError != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Settings error: $_settingsError',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: Icon(
            _healthy == true ? Icons.check_circle : Icons.tv,
            color: _healthy == true ? Colors.green : null,
          ),
          title: const Text('OBS WebSocket'),
          subtitle: Text(
            _healthy == null
                ? 'Connection has not been checked.'
                : _healthy!
                ? 'Connected and responding.'
                : 'Not connected or not configured.',
          ),
          trailing: FilledButton.icon(
            onPressed: _busy ? null : _checkConnection,
            icon: const Icon(Icons.sync),
            label: const Text('Check'),
          ),
        ),
      ),
      if (_error != null)
        Card(
          color: Theme.of(context).colorScheme.errorContainer,
          child: ListTile(
            leading: const Icon(Icons.error_outline),
            title: const Text('OBS connection error'),
            subtitle: Text('$_error'),
          ),
        ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Quick controls',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _sceneController,
                decoration: const InputDecoration(labelText: 'Scene name'),
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _busy || _sceneController.text.trim().isEmpty
                        ? null
                        : () => _invoke('scene', {
                            'scene': _sceneController.text.trim(),
                          }),
                    icon: const Icon(Icons.layers),
                    label: const Text('Set scene'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _invoke('streamStartStop', {
                            'streaming': 'toggle',
                          }),
                    icon: const Icon(Icons.broadcast_on_home),
                    label: const Text('Toggle stream'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _invoke('recordingStartStop', {
                            'recording': 'toggle',
                          }),
                    icon: const Icon(Icons.fiber_manual_record),
                    label: const Text('Toggle recording'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: _buildSceneCatalog(context),
        ),
      ),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Browser source',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _browserSourceController,
                decoration: const InputDecoration(labelText: 'Source name'),
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _browserUrlController,
                decoration: const InputDecoration(labelText: 'Overlay URL'),
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed:
                        _busy ||
                            _browserSourceController.text.trim().isEmpty ||
                            _browserUrlController.text.trim().isEmpty
                        ? null
                        : () => _invoke('browserUrl', {
                            'source': _browserSourceController.text.trim(),
                            'url': _browserUrlController.text.trim(),
                          }),
                    icon: const Icon(Icons.link),
                    label: const Text('Set URL'),
                  ),
                  OutlinedButton.icon(
                    onPressed:
                        _busy || _browserSourceController.text.trim().isEmpty
                        ? null
                        : () => _invoke('browserRefresh', {
                            'source': _browserSourceController.text.trim(),
                          }),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ],
  );
}
