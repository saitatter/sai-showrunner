import 'package:material_ui/material_ui.dart';

import 'workspace.dart';

import '../../app/workspace_context.dart';

Widget buildQueuesWorkspace(BuildContext context, WorkspaceHostContext host) =>
    QueueWorkspace(
      dataService: host.runtime.dataService,
      queue: host.runtime.actionQueue,
      queueManager: host.runtime.queueManager,
    );
