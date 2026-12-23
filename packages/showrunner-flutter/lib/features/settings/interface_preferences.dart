import 'package:flutter/foundation.dart';

import '../../plugins/registry/plugin_registry.dart';
import '../../services/showrunner_data_service.dart';
import '../dashboard/layout.dart';
import '../plugins/visibility.dart';

enum WindowCloseBehavior {
  ask,
  hideToTray,
  alwaysClose;

  static WindowCloseBehavior? fromStored(Object? value) => switch (value) {
    'ask' => WindowCloseBehavior.ask,
    'hideToTray' => WindowCloseBehavior.hideToTray,
    'alwaysClose' => WindowCloseBehavior.alwaysClose,
    _ => null,
  };
}

final class FlutterInterfacePreferences extends ChangeNotifier {
  FlutterInterfacePreferences({
    required this.dataService,
    Map<String, bool>? initialValues,
  }) {
    if (initialValues != null) {
      for (final entry in initialValues.entries) {
        if (_defaults.containsKey(entry.key)) _values[entry.key] = entry.value;
      }
    }
  }

  static const defaultProjectSidebarWidth = 300.0;
  static const minProjectSidebarWidth = 250.0;
  static const maxProjectSidebarWidth = 420.0;

  static const _defaults = <String, bool>{
    'compactProjectSidebar': false,
    'hideDisabledIntegrations': false,
    'hideNativeIntegrationShortcuts': true,
    'collapseIntegrationCategoriesByDefault': false,
    'showPluginSwitches': true,
  };

  final ShowRunnerDataService dataService;
  final Map<String, bool> _values = Map<String, bool>.from(_defaults);
  double _projectSidebarWidth = defaultProjectSidebarWidth;
  WindowCloseBehavior _windowCloseBehavior = WindowCloseBehavior.ask;
  DashboardLayout? _dashboardLayout;
  bool _loading = true;
  final _writes = <Future<void>>{};
  Future<void>? _loadFuture;
  Future<void>? _closeFuture;
  bool _disposed = false;

  bool get isLoading => _loading;
  bool get isSaving => _writes.isNotEmpty;

  bool value(String key) => _values[key] ?? false;

  bool get compactProjectSidebar => value('compactProjectSidebar');
  bool get hideDisabledIntegrations => value('hideDisabledIntegrations');
  bool get hideNativeIntegrationShortcuts =>
      value('hideNativeIntegrationShortcuts');
  bool get collapseIntegrationCategoriesByDefault =>
      value('collapseIntegrationCategoriesByDefault');
  bool get showPluginSwitches => value('showPluginSwitches');
  double get projectSidebarWidth => _projectSidebarWidth;
  WindowCloseBehavior get windowCloseBehavior => _windowCloseBehavior;

  /// The user's Home arrangement, or null while Home uses its defaults.
  DashboardLayout? get dashboardLayout => _dashboardLayout;

  Future<void> load() => _loadFuture ??= _load();
  Future<void> _load() async {
    try {
      final settings = await dataService.loadPluginSettings(
        'showrunner-flutter',
      );
      for (final entry in _defaults.entries) {
        final value = settings[entry.key];
        if (value is bool) _values[entry.key] = value;
      }
      _windowCloseBehavior =
          WindowCloseBehavior.fromStored(settings['windowCloseBehavior']) ??
          WindowCloseBehavior.ask;
      _dashboardLayout = DashboardLayout.fromStored(
        settings['dashboardLayout'],
      );
      final sidebarWidth = settings['projectSidebarWidth'];
      if (sidebarWidth is num && sidebarWidth.isFinite) {
        _projectSidebarWidth = _clampProjectSidebarWidth(
          sidebarWidth.toDouble(),
        );
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> setValue(String key, bool value) async {
    if (!_defaults.containsKey(key)) {
      throw ArgumentError.value(key, 'key');
    }
    final previous = _values[key]!;
    _values[key] = value;
    notifyListeners();
    try {
      await _saveValues();
    } catch (_) {
      _values[key] = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> reset() async {
    final previous = Map<String, bool>.from(_values);
    final previousSidebarWidth = _projectSidebarWidth;
    final previousCloseBehavior = _windowCloseBehavior;
    _values
      ..clear()
      ..addAll(_defaults);
    _projectSidebarWidth = defaultProjectSidebarWidth;
    _windowCloseBehavior = WindowCloseBehavior.ask;
    notifyListeners();
    try {
      await _saveValues();
    } catch (_) {
      _values
        ..clear()
        ..addAll(previous);
      _projectSidebarWidth = previousSidebarWidth;
      _windowCloseBehavior = previousCloseBehavior;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setProjectSidebarWidth(double width) async {
    final next = _clampProjectSidebarWidth(width);
    if (next == _projectSidebarWidth) return;
    final previous = _projectSidebarWidth;
    _projectSidebarWidth = next;
    notifyListeners();
    try {
      await _saveValues();
    } catch (_) {
      _projectSidebarWidth = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setDashboardLayout(DashboardLayout? layout) async {
    final previous = _dashboardLayout;
    _dashboardLayout = layout;
    notifyListeners();
    try {
      await _saveValues();
    } catch (_) {
      _dashboardLayout = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setWindowCloseBehavior(WindowCloseBehavior behavior) async {
    if (behavior == _windowCloseBehavior) return;
    final previous = _windowCloseBehavior;
    _windowCloseBehavior = behavior;
    notifyListeners();
    try {
      await _saveValues();
    } catch (_) {
      _windowCloseBehavior = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> enableAllPlugins(DartPluginRegistry registry) async {
    for (final plugin in registry.plugins) {
      await persistPluginEnabled(
        dataService: dataService,
        registry: registry,
        pluginId: plugin.id.value,
        enabled: true,
      );
    }
  }

  Future<void> _saveValues() {
    if (_disposed) {
      return Future.error(StateError('Interface preferences are closed.'));
    }
    final operation = dataService.updatePluginSettings('showrunner-flutter', {
      ..._values,
      'windowCloseBehavior': _windowCloseBehavior.name,
      'projectSidebarWidth': _projectSidebarWidth,
      'dashboardLayout': _dashboardLayout?.toStored(),
    });
    _writes.add(operation);
    notifyListeners();
    void finished() {
      _writes.remove(operation);
      notifyListeners();
    }

    operation.then<void>(
      (_) => finished(),
      onError: (Object _, StackTrace _) => finished(),
    );
    return operation;
  }

  Future<void> close() => _closeFuture ??= _close();
  Future<void> _close() async {
    try {
      await Future.wait([?_loadFuture, ..._writes]);
    } finally {
      dispose();
    }
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    super.dispose();
  }
}

double _clampProjectSidebarWidth(double width) {
  if (!width.isFinite) {
    return FlutterInterfacePreferences.defaultProjectSidebarWidth;
  }
  return width.clamp(
    FlutterInterfacePreferences.minProjectSidebarWidth,
    FlutterInterfacePreferences.maxProjectSidebarWidth,
  );
}

final class InterfacePreferenceDefinition {
  const InterfacePreferenceDefinition({
    required this.key,
    required this.title,
    required this.description,
  });

  final String key;
  final String title;
  final String description;
}

const interfacePreferenceDefinitions = <InterfacePreferenceDefinition>[
  InterfacePreferenceDefinition(
    key: 'compactProjectSidebar',
    title: 'Compact integration sidebar',
    description: 'Use denser rows and a narrower integrations column.',
  ),
  InterfacePreferenceDefinition(
    key: 'hideDisabledIntegrations',
    title: 'Hide disabled integrations',
    description: 'Remove disabled plugins from the left integrations catalog.',
  ),
  InterfacePreferenceDefinition(
    key: 'hideNativeIntegrationShortcuts',
    title: 'Hide duplicate native shortcuts',
    description: 'Keep core providers in the integrations catalog only.',
  ),
  InterfacePreferenceDefinition(
    key: 'collapseIntegrationCategoriesByDefault',
    title: 'Collapse integration categories by default',
    description: 'Start grouped integration sections collapsed.',
  ),
  InterfacePreferenceDefinition(
    key: 'showPluginSwitches',
    title: 'Show plugin switches in sidebar',
    description: 'Display enable and disable controls beside each plugin.',
  ),
];
