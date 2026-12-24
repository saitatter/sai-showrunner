import 'package:material_ui/material_ui.dart';

import '../../app/workspace_registry.dart';
import 'widgets.dart';

/// Host-owned Home widget with one-click access to common workspaces.
class ShortcutsDashboardCard extends StatelessWidget {
  const ShortcutsDashboardCard({super.key, required this.onOpenWorkspace});

  final ValueChanged<WorkspaceId> onOpenWorkspace;

  @override
  Widget build(BuildContext context) => DashboardCard(
    icon: Icons.near_me_outlined,
    title: 'Shortcuts',
    grow: true,
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (label, icon, workspace) in const [
          ('Chat', Icons.forum_outlined, WorkspaceIds.chat),
          ('Chat Commands', Icons.terminal, WorkspaceIds.chatCommands),
          ('Queues', Icons.queue_music, WorkspaceIds.queues),
          ('Variables', Icons.data_object, WorkspaceIds.variables),
          (
            'Viewer Variables',
            Icons.person_search_outlined,
            WorkspaceIds.viewerVariables,
          ),
          (
            'Diagnostics',
            Icons.monitor_heart_outlined,
            WorkspaceIds.diagnostics,
          ),
          ('Settings', Icons.settings_outlined, WorkspaceIds.settings),
        ])
          OutlinedButton.icon(
            onPressed: () => onOpenWorkspace(workspace),
            icon: Icon(icon, size: 17),
            label: Text(label),
          ),
      ],
    ),
  );
}
