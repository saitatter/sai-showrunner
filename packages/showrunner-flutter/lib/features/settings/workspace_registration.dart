import 'package:material_ui/material_ui.dart';

import 'workspace.dart';

import '../../app/workspace_context.dart';

Widget buildSettingsWorkspace(
  BuildContext context,
  WorkspaceHostContext host,
) => SettingsWorkspace(
  preferences: host.interfacePreferences,
  registryFuture: host.runtime.pluginRegistryFuture,
  dataService: host.runtime.dataService,
  commands: host.runtime.chatRuntime?.commands,
  onProjectImported: host.support.onProjectImported,
  onRestartRequested: host.support.onRestartRequested,
);
