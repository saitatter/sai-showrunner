import 'package:flutter/widgets.dart';

import '../../app/workspace_registry.dart';
import '../../services/showrunner_data_service.dart';
import '../runtime/provider_event_workers.dart';
import 'plugin_registry.dart';

/// Layout slots on the main Home dashboard where plugins may contribute cards.
enum DashboardCardSlot { top, main, bottom }

/// Typed dependencies passed to plugin-owned Home dashboard cards.
final class DartPluginDashboardContext {
  const DartPluginDashboardContext({
    required this.dataService,
    required this.providerEvents,
    required this.registryFuture,
    required this.onOpenWorkspace,
    this.onOpenPlugin,
    this.refreshRevision = 0,
  });

  final ShowRunnerDataService dataService;
  final ProviderEventRuntime providerEvents;
  final Future<DartPluginRegistry> registryFuture;
  final ValueChanged<WorkspaceId> onOpenWorkspace;
  final ValueChanged<String>? onOpenPlugin;
  final int refreshRevision;

  void openPlugin(String pluginId) {
    final open = onOpenPlugin;
    if (open != null) {
      open(pluginId);
    } else {
      onOpenWorkspace(WorkspaceIds.plugins);
    }
  }
}

/// Declarative registration of a plugin-owned dashboard widget.
final class DartPluginDashboardContribution {
  const DartPluginDashboardContribution({
    required this.id,
    required this.slot,
    this.order = 100,
    required this.builder,
  });

  final String id;
  final DashboardCardSlot slot;
  final int order;
  final Widget Function(BuildContext context, DartPluginDashboardContext host)
  builder;
}
