import 'package:material_ui/material_ui.dart';

import 'main_dashboard_workspace.dart';

import '../../app/workspace_context.dart';
import '../../app/workspace_registry.dart';

Widget buildHomeWorkspace(BuildContext context, WorkspaceHostContext host) =>
    MainDashboardWorkspace(
      dataService: host.runtime.dataService,
      actionQueue: host.runtime.actionQueue,
      queueManager: host.runtime.queueManager,
      providerEvents: host.runtime.providerEvents,
      registryFuture: host.runtime.pluginRegistryFuture,
      onOpenWorkspace: host.navigation.onDestinationSelected,
      onOpenPlugin: (pluginId) {
        host.navigation.onPluginSelected?.call(pluginId);
        host.navigation.onDestinationSelected(WorkspaceIds.plugins);
      },
      isActive: host.navigation.selectedWorkspace == WorkspaceIds.home,
      preferences: host.interfacePreferences,
      catalogRevision: host.resources.projectCatalogRevision,
    );
