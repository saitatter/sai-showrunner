import 'package:flutter/widgets.dart';

import '../../app/workspace_registry.dart';
import '../../services/showrunner_data_service.dart';
import '../runtime/provider_event_workers.dart';
import 'plugin_registry.dart';

/// Default position of a plugin card on Home, used until the user arranges it.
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
    required this.title,
    required this.slot,
    this.order = 100,
    this.shownByDefault = true,
    required this.builder,
  });

  final String id;

  /// Name shown when arranging Home and in its Add widget menu.
  final String title;
  final DashboardCardSlot slot;
  final int order;

  /// Optional widgets start in the Add widget menu instead of on Home.
  final bool shownByDefault;
  final Widget Function(BuildContext context, DartPluginDashboardContext host)
  builder;
}
