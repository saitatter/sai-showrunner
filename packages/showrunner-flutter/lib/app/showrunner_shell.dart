import 'workspace_context.dart';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'commands/app_command.dart';
import 'feedback.dart';
import '../design_system/controls/controls.dart';
import '../design_system/tokens/tokens.dart';
import 'project_panel.dart';
import 'system_bar.dart';
import 'workspace_registry.dart';
import 'workspace_host.dart';
import '../features/plugins/visibility.dart';
import '../features/settings/interface_preferences.dart';
import '../services/project_catalog_service.dart';

class ShowRunnerShell extends StatelessWidget {
  const ShowRunnerShell({
    super.key,
    required this.runtime,
    required this.graph,
    required this.navigation,
    required this.resources,
    required this.profiles,
    required this.automations,
    required this.support,
    required this.interfacePreferences,
    required this.commands,
    this.workspaceRegistry = const WorkspaceRegistry(),
  });
  final RuntimeStatusSources runtime;
  final GraphWorkspacePorts graph;
  final WorkspaceNavigationState navigation;
  final ResourceWorkspacePorts resources;
  final ProfileWorkspacePorts profiles;
  final AutomationWorkspaceActions automations;
  final WorkspaceSupportPorts support;
  final FlutterInterfacePreferences interfacePreferences;
  final AppCommandRegistry commands;
  final WorkspaceRegistry workspaceRegistry;

  @override
  Widget build(BuildContext context) {
    final tabs = navigation.openWorkspaces.isEmpty
        ? [navigation.selectedWorkspace]
        : navigation.openWorkspaces;
    final selectedTab = tabs.indexOf(navigation.selectedWorkspace);
    void runCommand(String id) {
      unawaited(commands.run(id, AppCommandContext(buildContext: context)));
    }

    final workspaceHost = WorkspaceHostContext(
      runtime: runtime,
      graph: graph,
      navigation: navigation,
      resources: resources,
      profiles: profiles,
      automations: automations,
      support: support,
      interfacePreferences: interfacePreferences,
      commands: commands,
    );

    final shell = Material(
      color: ShowRunnerColors.background,
      child: Column(
        children: [
          ShowRunnerSystemBar(commands: commands),
          Expanded(
            child: Row(
              children: [
                ListenableBuilder(
                  listenable: interfacePreferences,
                  builder: (context, child) => _ResizableProjectSidebar(
                    initialWidth: interfacePreferences.compactProjectSidebar
                        ? FlutterInterfacePreferences.minProjectSidebarWidth
                        : interfacePreferences.projectSidebarWidth,
                    onWidthChanged: interfacePreferences.setProjectSidebarWidth,
                    child: ShowRunnerProjectPanel(
                      selectedWorkspace: navigation.selectedWorkspace,
                      pluginRegistryFuture: runtime.pluginRegistryFuture,
                      preferences: interfacePreferences,
                      selectedPluginId: navigation.selectedPluginId,
                      callbacks: ProjectPanelCallbacks(
                        onDestinationSelected: navigation.onDestinationSelected,
                        onPluginSelected: (pluginId) {
                          navigation.onPluginSelected?.call(pluginId);
                          navigation.onDestinationSelected(
                            WorkspaceIds.plugins,
                          );
                        },
                        onPluginToggle: (pluginId, enabled) =>
                            _setPluginEnabled(context, pluginId, enabled),
                        onOpenAutomation: automations.onOpenAutomation,
                        onRenameAutomation: automations.onRenameAutomation,
                        onDeleteAutomation: automations.onDeleteAutomationItem,
                        onCreateAutomation: automations.onCreateAutomation,
                        onRenameProfile: profiles.onRenameProfile,
                        onDeleteProfile: profiles.onDeleteProfile,
                        onCreateProfile: profiles.onCreateProfile,
                        onResourceSelected: resources.onResourceSelected,
                        onOpenResource: resources.onOpenResource,
                        onRenameResource: resources.onRenameResource,
                        onDeleteResource: resources.onDeleteResource,
                        onCreateResource: resources.onCreateResource,
                        onOpenProfile: (fileName) {
                          navigation.onDestinationSelected(
                            WorkspaceIds.profiles,
                          );
                          return profiles.profileController?.openProfile(
                            fileName,
                          );
                        },
                      ),
                      catalogService: ShowRunnerProjectCatalogService(
                        runtime.dataService.userDirectory,
                      ),
                      catalogRevision: resources.projectCatalogRevision,
                      activeAutomationFile: graph.activeAutomationFile,
                      selectedResourceType: navigation.selectedResourceType,
                      selectedResourceId: navigation.selectedResourceId,
                    ),
                  ),
                ),
                Expanded(
                  child: IndexedStack(
                    index: selectedTab < 0 ? 0 : selectedTab,
                    children: [
                      for (final tab in tabs)
                        KeyedSubtree(
                          key: ValueKey(tab),
                          child: workspaceRegistry.build(
                            context,
                            tab,
                            workspaceHost,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return CallbackShortcuts(
      bindings: {
        for (final command in commands.shortcutCommands)
          for (final activator in command.activators)
            activator: () => runCommand(command.id),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(resizeToAvoidBottomInset: false, body: shell),
      ),
    );
  }

  Future<void> _setPluginEnabled(
    BuildContext context,
    String pluginId,
    bool enabled,
  ) async {
    try {
      final registry = await runtime.pluginRegistryFuture;
      await persistPluginEnabled(
        dataService: runtime.dataService,
        registry: registry,
        pluginId: pluginId,
        enabled: enabled,
      );
    } catch (error) {
      if (!context.mounted) return;
      showShowRunnerFeedback(
        context,
        'Unable to update plugin: $error',
        severity: ShowRunnerFeedbackSeverity.error,
      );
    }
  }
}

class _ResizableProjectSidebar extends StatefulWidget {
  const _ResizableProjectSidebar({
    required this.initialWidth,
    required this.child,
    this.onWidthChanged,
  });

  final double initialWidth;
  final Widget child;
  final FutureOr<void> Function(double width)? onWidthChanged;

  @override
  State<_ResizableProjectSidebar> createState() =>
      _ResizableProjectSidebarState();
}

class _ResizableProjectSidebarState extends State<_ResizableProjectSidebar> {
  late double _width = _clampWidth(widget.initialWidth);
  bool _dragging = false;

  @override
  void didUpdateWidget(covariant _ResizableProjectSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.initialWidth != widget.initialWidth) {
      _width = _clampWidth(widget.initialWidth);
    }
  }

  void _resize(double delta) {
    final next = _clampWidth(_width + delta);
    if (next == _width) return;
    setState(() {
      _dragging = true;
      _width = next;
    });
  }

  void _finishResize() {
    if (!_dragging) return;
    setState(() => _dragging = false);
    final callback = widget.onWidthChanged;
    if (callback != null) {
      unawaited(Future<void>.sync(() => callback(_width)).catchError((_) {}));
    }
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(width: _width, child: widget.child),
      SrSplitter(
        axis: Axis.vertical,
        onDelta: _resize,
        onDragEnd: _finishResize,
      ),
    ],
  );
}

double _clampWidth(double width) => width.clamp(
  FlutterInterfacePreferences.minProjectSidebarWidth,
  FlutterInterfacePreferences.maxProjectSidebarWidth,
);
