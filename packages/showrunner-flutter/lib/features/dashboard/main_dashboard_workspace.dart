import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/workspace_registry.dart';
import '../../design_system/dashboard_card.dart';
import '../../design_system/workspace_notice.dart';
import '../../plugins/registry/plugin_registry.dart';
import '../../plugins/registry/plugin_ui_registry.dart';
import '../../plugins/runtime/provider_event_workers.dart';
import '../../runtime/action_queue.dart';
import '../../runtime/automation_queue_manager.dart';
import '../../schema/queue.dart';
import '../../services/showrunner_data_service.dart';
import 'queue_dashboard_card.dart';

typedef QueueCatalogEntry = ({
  String fileName,
  QueueConfig? config,
  Object? error,
});

/// The desktop Home dashboard.
///
/// Provider-specific cards (OBS, Twitch, Stream Plans, etc.) are contributed by
/// their own plugins through [FlutterPluginRegistry.registerDashboardWidget],
/// keeping this workspace free of provider-specific imports.
class MainDashboardWorkspace extends StatefulWidget {
  const MainDashboardWorkspace({
    super.key,
    required this.dataService,
    required this.actionQueue,
    required this.providerEvents,
    required this.registryFuture,
    this.queueManager,
    required this.onOpenWorkspace,
    this.onOpenPlugin,
    this.queuesLoader,
    this.isActive = true,
    this.catalogRevision = 0,
  });

  final ShowRunnerDataService dataService;
  final DartActionQueue actionQueue;
  final DartAutomationQueueManager? queueManager;
  final ProviderEventRuntime providerEvents;
  final Future<DartPluginRegistry> registryFuture;
  final ValueChanged<WorkspaceId> onOpenWorkspace;
  final ValueChanged<String>? onOpenPlugin;
  final Future<List<QueueCatalogEntry>> Function()? queuesLoader;
  final bool isActive;
  final int catalogRevision;

  @override
  State<MainDashboardWorkspace> createState() => _MainDashboardWorkspaceState();
}

final class _DashboardLoadResult {
  const _DashboardLoadResult({required this.registry, required this.queues});

  final DartPluginRegistry registry;
  final List<QueueCatalogEntry> queues;
}

class _MainDashboardWorkspaceState extends State<MainDashboardWorkspace> {
  late Future<_DashboardLoadResult> _loadFuture;
  int _refreshRevision = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _loadFuture = _load();
  }

  Future<_DashboardLoadResult> _load() async {
    final results = await Future.wait<Object>([
      widget.registryFuture,
      widget.queuesLoader?.call() ??
          widget.dataService.storage.queueConfigs.list(),
    ]);
    return _DashboardLoadResult(
      registry: results[0] as DartPluginRegistry,
      queues: results[1] as List<QueueCatalogEntry>,
    );
  }

  @override
  void didUpdateWidget(MainDashboardWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    final becameActive = widget.isActive && !oldWidget.isActive;
    final catalogChanged = widget.catalogRevision != oldWidget.catalogRevision;
    if (becameActive || catalogChanged) {
      _refreshRevision++;
      _reload();
    } else if (oldWidget.dataService != widget.dataService ||
        oldWidget.registryFuture != widget.registryFuture ||
        oldWidget.queuesLoader != widget.queuesLoader) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_DashboardLoadResult>(
    future: _loadFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError) {
        return WorkspaceNotice(
          title: 'Dashboard unavailable',
          message:
              'Dashboard resources could not be loaded. Check storage access and retry.',
          action: OutlinedButton.icon(
            onPressed: () => setState(_reload),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        );
      }
      final data = snapshot.data!;
      final host = DartPluginDashboardContext(
        dataService: widget.dataService,
        providerEvents: widget.providerEvents,
        registryFuture: widget.registryFuture,
        onOpenWorkspace: widget.onOpenWorkspace,
        onOpenPlugin: widget.onOpenPlugin,
        refreshRevision: _refreshRevision,
      );
      final topWidgets = data.registry.dashboardWidgetsForSlot(
        DashboardCardSlot.top,
      );
      final mainWidgets = data.registry.dashboardWidgetsForSlot(
        DashboardCardSlot.main,
      );
      final bottomWidgets = data.registry.dashboardWidgetsForSlot(
        DashboardCardSlot.bottom,
      );
      return DashboardScroll(
        children: [
          for (final contribution in topWidgets) ...[
            KeyedSubtree(
              key: ValueKey('dashboard-widget-${contribution.id}'),
              child: contribution.builder(context, host),
            ),
            const SizedBox(height: 8),
          ],
          if (mainWidgets.isNotEmpty) ...[
            _buildMainSlot(context, mainWidgets, host),
            const SizedBox(height: 8),
          ],
          _buildQueueSection(data.queues),
          for (final contribution in bottomWidgets) ...[
            const SizedBox(height: 8),
            KeyedSubtree(
              key: ValueKey('dashboard-widget-${contribution.id}'),
              child: contribution.builder(context, host),
            ),
          ],
        ],
      );
    },
  );

  Widget _buildMainSlot(
    BuildContext context,
    List<DartPluginDashboardContribution> contributions,
    DartPluginDashboardContext host,
  ) {
    final built = [
      for (final contribution in contributions)
        KeyedSubtree(
          key: ValueKey('dashboard-widget-${contribution.id}'),
          child: contribution.builder(context, host),
        ),
    ];
    if (built.length == 1) return built.first;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < built.length; i++) ...[
                if (i > 0) const SizedBox(height: 8),
                built[i],
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < built.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: built[i]),
            ],
          ],
        );
      },
    );
  }

  Widget _buildQueueSection(List<QueueCatalogEntry> queues) {
    final validQueues = queues.where((entry) => entry.config != null).toList();
    if (validQueues.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in validQueues)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QueueDashboardCard(
              name: entry.config!.name.isEmpty
                  ? entry.fileName
                  : entry.config!.name,
              queueId: entry.fileName,
              queueManager: widget.queueManager,
              queue: widget.actionQueue,
              onOpen: () => widget.onOpenWorkspace(WorkspaceIds.queues),
            ),
          ),
      ],
    );
  }
}
