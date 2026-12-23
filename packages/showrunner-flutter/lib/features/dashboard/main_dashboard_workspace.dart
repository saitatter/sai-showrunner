import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/workspace_registry.dart';
import '../../app/feedback.dart';
import '../../design_system/dashboard_card.dart';
import '../../design_system/tokens/tokens.dart';
import '../../design_system/workspace_notice.dart';
import '../../plugins/registry/plugin_registry.dart';
import '../../plugins/registry/plugin_ui_registry.dart';
import '../../plugins/runtime/provider_event_workers.dart';
import '../../runtime/action_queue.dart';
import '../../runtime/automation_queue_manager.dart';
import '../../schema/queue.dart';
import '../../services/showrunner_data_service.dart';
import '../plugins/plugin_icon_tile.dart';
import '../settings/interface_preferences.dart';
import 'dashboard_grid.dart';
import 'layout.dart';
import 'queue_dashboard_card.dart';
import 'shortcuts_card.dart';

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
    this.preferences,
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

  /// Stores the user's arrangement; without it Home shows its defaults.
  final FlutterInterfacePreferences? preferences;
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
  bool _editing = false;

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
      final items = _items(data, host);
      final preferences = widget.preferences;
      return preferences == null
          ? _buildHome(items, null)
          : ListenableBuilder(
              listenable: preferences,
              builder: (context, _) => _buildHome(items, preferences),
            );
    },
  );

  List<DashboardItem> _items(
    _DashboardLoadResult data,
    DartPluginDashboardContext host,
  ) {
    List<DashboardItem> contributed(DashboardCardSlot slot) => [
      for (final (pluginId, contribution)
          in data.registry.dashboardWidgetsForSlot(slot))
        DashboardItem(
          option: DashboardWidgetOption(
            id: contribution.id,
            defaultWidth: slot == DashboardCardSlot.main
                ? DashboardWidgetWidth.half
                : DashboardWidgetWidth.full,
            shownByDefault: contribution.shownByDefault,
          ),
          title: contribution.title,
          icon: PluginIconTile.plugin(pluginId.value, size: 24),
          builder: (context) => contribution.builder(context, host),
        ),
    ];
    return [
      ...contributed(DashboardCardSlot.top),
      ...contributed(DashboardCardSlot.main),
      for (final entry in data.queues)
        if (entry.config case final config?)
          DashboardItem(
            option: DashboardWidgetOption(id: 'queue:${entry.fileName}'),
            title: config.name.isEmpty ? entry.fileName : config.name,
            icon: const PluginIconTile.icon(
              Icons.queue_music,
              color: ShowRunnerColors.accentText,
              size: 24,
            ),
            builder: (context) => QueueDashboardCard(
              name: config.name.isEmpty ? entry.fileName : config.name,
              queueId: entry.fileName,
              queueManager: widget.queueManager,
              queue: widget.actionQueue,
              onOpen: () => widget.onOpenWorkspace(WorkspaceIds.queues),
            ),
          ),
      ...contributed(DashboardCardSlot.bottom),
      DashboardItem(
        option: const DashboardWidgetOption(
          id: 'home.shortcuts',
          shownByDefault: false,
        ),
        title: 'Shortcuts',
        icon: const PluginIconTile.icon(
          Icons.near_me_outlined,
          color: ShowRunnerColors.accentText,
          size: 24,
        ),
        builder: (context) =>
            ShortcutsDashboardCard(onOpenWorkspace: widget.onOpenWorkspace),
      ),
    ];
  }

  Widget _buildHome(
    List<DashboardItem> items,
    FlutterInterfacePreferences? preferences,
  ) {
    final layout = (preferences?.dashboardLayout ?? DashboardLayout())
        .withAvailable([for (final item in items) item.option]);
    final byId = {for (final item in items) item.id: item};
    final placed = [
      for (final placement in layout.placements)
        if (byId[placement.id] case final item?) (item, placement.width),
    ];
    final shown = {for (final (item, _) in placed) item.id};
    final available = [
      for (final item in items)
        if (!shown.contains(item.id)) item,
    ];
    void save(DashboardLayout? next) {
      if (preferences != null) unawaited(_saveLayout(preferences, next));
    }

    return DashboardScroll(
      children: [
        if (preferences != null) ...[
          _HomeHeader(
            editing: _editing,
            available: available,
            onEdit: () => setState(() => _editing = true),
            onDone: () => setState(() => _editing = false),
            onReset: preferences.dashboardLayout == null
                ? null
                : () => save(null),
            onAdd: (item) => save(layout.add(item.option)),
          ),
          const SizedBox(height: 10),
        ],
        if (placed.isEmpty)
          const WorkspaceNotice(
            title: 'Home is empty',
            message: 'Choose Customize, then Add widget to fill this page.',
          )
        else
          DashboardGrid(
            items: placed,
            editing: _editing && preferences != null,
            onMove: (id, target) => save(layout.moveTo(id, target)),
            onRemove: (id) => save(layout.remove(id)),
            onToggleWidth: (id) => save(layout.toggleWidth(id)),
          ),
      ],
    );
  }

  Future<void> _saveLayout(
    FlutterInterfacePreferences preferences,
    DashboardLayout? layout,
  ) async {
    try {
      await preferences.setDashboardLayout(layout);
    } catch (_) {
      if (!mounted) return;
      showShowRunnerFeedback(
        context,
        'Home layout could not be saved. Check storage access and try again.',
        severity: ShowRunnerFeedbackSeverity.error,
      );
    }
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.editing,
    required this.available,
    required this.onEdit,
    required this.onDone,
    required this.onReset,
    required this.onAdd,
  });

  final bool editing;
  final List<DashboardItem> available;
  final VoidCallback onEdit;
  final VoidCallback onDone;
  final VoidCallback? onReset;
  final ValueChanged<DashboardItem> onAdd;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          editing ? 'Customize Home' : 'Home',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      if (!editing)
        OutlinedButton.icon(
          onPressed: onEdit,
          icon: const Icon(Icons.dashboard_customize_outlined, size: 17),
          label: const Text('Customize'),
        )
      else ...[
        MenuAnchor(
          menuChildren: [
            if (available.isEmpty)
              const MenuItemButton(
                child: Text('Every widget is already on Home'),
              ),
            for (final item in available)
              MenuItemButton(
                leadingIcon: item.icon,
                onPressed: () => onAdd(item),
                child: Text(item.title),
              ),
          ],
          builder: (context, menu, _) => OutlinedButton.icon(
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            icon: const Icon(Icons.add, size: 17),
            label: const Text('Add widget'),
          ),
        ),
        const SizedBox(width: 8),
        TextButton(onPressed: onReset, child: const Text('Reset')),
        const SizedBox(width: 8),
        FilledButton(onPressed: onDone, child: const Text('Done')),
      ],
    ],
  );
}
