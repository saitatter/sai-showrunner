import 'package:material_ui/material_ui.dart';

import 'workspace.dart';

import '../../app/workspace_context.dart';

Widget buildRemoteWorkspace(BuildContext context, WorkspaceHostContext host) =>
    RemoteWorkspace(
      dataService: host.runtime.dataService,
      registryFuture: host.runtime.pluginRegistryFuture,
    );
