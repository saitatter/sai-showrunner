import 'package:material_ui/material_ui.dart';

import '../../../design_system/brand_icons.dart';
import '../../../design_system/dashboard_card.dart';
import '../../registry/plugin_dashboard_contract.dart';
import '../../runtime/provider_worker_status.dart';

/// Optional Home widget with the state of the YouTube live chat connection.
class YouTubeDashboardCard extends StatelessWidget {
  const YouTubeDashboardCard({super.key, required this.host});

  final DartPluginDashboardContext host;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: host.providerEvents,
    builder: (context, _) {
      final events = host.providerEvents;
      final state = events.youtubeState;
      final title = events.youtubeBroadcast?['title']?.toString();
      final running = state == ProviderWorkerState.running;
      return DashboardCard(
        iconWidget: const YoutubeBrandIcon(size: 17),
        title: 'YouTube',
        grow: true,
        child: Row(
          children: [
            Icon(
              running ? Icons.check_circle : Icons.circle_outlined,
              size: 18,
              color: switch (state) {
                ProviderWorkerState.running => Colors.green,
                ProviderWorkerState.error => Theme.of(
                  context,
                ).colorScheme.error,
                _ => Colors.white38,
              },
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    running && title != null && title.isNotEmpty
                        ? title
                        : 'Live chat',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    state.label,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => host.openPlugin('youtube'),
              child: const Text('Open YouTube'),
            ),
          ],
        ),
      );
    },
  );
}
