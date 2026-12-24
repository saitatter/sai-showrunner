import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../design_system/brand_icons.dart';
import '../../../design_system/dashboard_card.dart';
import '../../../design_system/fitted_body.dart';
import '../../../design_system/workspace_notice.dart';
import '../../../schema/resource.dart';
import '../../registry/plugin_dashboard_contract.dart';
import '../../registry/plugin_registry.dart';

class ObsDashboardSection extends StatefulWidget {
  const ObsDashboardSection({super.key, required this.host});

  final DartPluginDashboardContext host;

  @override
  State<ObsDashboardSection> createState() => _ObsDashboardSectionState();
}

class _ObsDashboardSectionState extends State<ObsDashboardSection> {
  late Future<List<ResourceData>> _connectionsFuture;

  @override
  void initState() {
    super.initState();
    _connectionsFuture = _load();
  }

  @override
  void didUpdateWidget(covariant ObsDashboardSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.host.dataService != widget.host.dataService ||
        oldWidget.host.refreshRevision != widget.host.refreshRevision) {
      _connectionsFuture = _load();
    }
  }

  Future<List<ResourceData>> _load() => widget.host.dataService.storage
      .resource(const ResourceTypeId('OBSConnection'))
      .list();

  @override
  Widget build(BuildContext context) => FutureBuilder<List<ResourceData>>(
    future: _connectionsFuture,
    builder: (context, snapshot) {
      final connections = snapshot.data ?? const <ResourceData>[];
      if (connections.isEmpty) {
        return DashboardCard(
          iconWidget: const ObsBrandIcon(size: 18),
          title: 'OBS',
          child: LayoutBuilder(
            builder: (context, constraints) => WorkspaceNotice(
              stacked: constraints.maxWidth < 380,
              message:
                  "ShowRunner can control OBS, but you haven't set up the connection yet.",
              icon: Icons.warning_amber,
              color: const Color(0xffffb74d),
              action: FilledButton(
                onPressed: () => widget.host.openPlugin('obs'),
                child: const Text('Setup OBS'),
              ),
            ),
          ),
        );
      }
      final cards = [
        for (final connection in connections)
          ObsConnectionDashboardCard(
            connection: connection,
            registryFuture: widget.host.registryFuture,
            onOpenControls: () => widget.host.openPlugin('obs'),
            onEdit: () => widget.host.openPlugin('obs'),
          ),
      ];
      if (cards.length == 1) return cards.single;
      return FittedBody(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const spacing = 8.0, minimum = 280.0;
            final width = constraints.maxWidth;
            final columns = ((width + spacing) / (minimum + spacing))
                .floor()
                .clamp(1, cards.length);
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final card in cards)
                  SizedBox(
                    // Rounded down so a full row never wraps early.
                    width: ((width - spacing * (columns - 1)) / columns)
                        .floorToDouble(),
                    child: card,
                  ),
              ],
            );
          },
        ),
      );
    },
  );
}

class ObsConnectionDashboardCard extends StatelessWidget {
  const ObsConnectionDashboardCard({
    super.key,
    required this.connection,
    required this.registryFuture,
    required this.onOpenControls,
    required this.onEdit,
  });

  final ResourceData connection;
  final Future<DartPluginRegistry> registryFuture;
  final VoidCallback onOpenControls;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) => DashboardCard(
    iconWidget: const ObsBrandIcon(size: 18),
    title: connection.name,
    grow: true,
    child: FutureBuilder<bool>(
      future: registryFuture.then(
        (registry) => registry.checkHealthId(const PluginId('obs')),
      ),
      builder: (context, snapshot) {
        final healthy = snapshot.data == true;
        final checking = snapshot.connectionState == ConnectionState.waiting;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  checking
                      ? Icons.sync
                      : healthy
                      ? Icons.check_circle
                      : Icons.error_outline,
                  color: checking
                      ? null
                      : healthy
                      ? Colors.green
                      : Colors.orange,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    checking
                        ? 'Checking connection...'
                        : healthy
                        ? 'Connected and responding.'
                        : 'Not connected or not configured.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: onOpenControls,
                  child: const Text('Open OBS controls'),
                ),
                TextButton(onPressed: onEdit, child: const Text('Edit')),
              ],
            ),
          ],
        );
      },
    ),
  );
}
