import 'package:material_ui/material_ui.dart';

import 'workspace.dart';
import '../../app/workspace_registry.dart';

import '../../app/workspace_context.dart';

Widget buildSetupWorkspace(BuildContext context, WorkspaceHostContext host) =>
    SetupWorkspace(
      dataService: host.runtime.dataService,
      onOpenPlugin: (pluginId) {
        host.navigation.onPluginSelected?.call(pluginId);
        host.navigation.onDestinationSelected(WorkspaceIds.plugins);
      },
    );
