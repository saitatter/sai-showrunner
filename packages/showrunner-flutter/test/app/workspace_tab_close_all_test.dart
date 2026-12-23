import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:showrunner_flutter/app/commands/app_command.dart';
import 'package:showrunner_flutter/app/showrunner_shell.dart';
import 'package:showrunner_flutter/app/startup_health.dart';
import 'package:showrunner_flutter/app/workspace_context.dart';
import 'package:showrunner_flutter/app/workspace_document_manager.dart';
import 'package:showrunner_flutter/app/workspace_registry.dart';
import 'package:showrunner_flutter/features/settings/interface_preferences.dart';
import 'package:showrunner_flutter/graph/controller/automation_editor_controller.dart';
import 'package:showrunner_flutter/graph/domain/automation_document.dart';
import 'package:showrunner_flutter/plugins/registry/plugin_registry.dart';
import 'package:showrunner_flutter/plugins/runtime/provider_event_workers.dart';
import 'package:showrunner_flutter/runtime/action_queue.dart';
import 'package:showrunner_flutter/runtime/profile_runtime.dart';
import 'package:showrunner_flutter/services/plugin_event_hub.dart';
import 'package:showrunner_flutter/services/showrunner_data_service.dart';

void main() {
  testWidgets(
    'ShowRunnerShell switches workspaces directly from the sidebar without a top tab bar',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final dataService = ShowRunnerDataService(Directory.systemTemp);
      final manager = WorkspaceDocumentManager(initial: [WorkspaceIds.home]);
      final prefs = FlutterInterfacePreferences(dataService: dataService);
      addTearDown(prefs.dispose);
      final hub = DartPluginEventHub();
      addTearDown(hub.dispose);
      final registry = DartPluginRegistry();
      addTearDown(registry.dispose);
      final graphEditor = AutomationEditorController(
        document: AutomationDocument.empty(),
        registry: registry,
      );
      addTearDown(graphEditor.dispose);
      final actionQueue = DartActionQueue();
      final providerEvents = ProviderEventRuntime(
        dataService: dataService,
        eventHub: hub,
      );
      addTearDown(providerEvents.dispose);
      final registryFuture = Future.value(registry);
      final profileRuntime = DartProfileRuntime(registry: registry);
      final profileRuntimeFuture = Future.value(profileRuntime);
      final healthFuture = Future.value(
        const StartupHealthSnapshot(state: StartupHealthState.ready),
      );
      final commands = AppCommandRegistry(const []);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: StatefulBuilder(
            builder: (context, setState) => ShowRunnerShell(
              runtime: RuntimeStatusSources(
                dataService: dataService,
                actionQueue: actionQueue,
                healthFuture: healthFuture,
                providerEvents: providerEvents,
                pluginRegistryFuture: registryFuture,
                profileRuntimeFuture: profileRuntimeFuture,
              ),
              graph: GraphWorkspacePorts(
                graphEditor: graphEditor,
                showGraphEditor: false,
                onRunGraph: () async {},
                onRunNode: null,
                activeAutomationFile: null,
              ),
              navigation: WorkspaceNavigationState(
                selectedWorkspace: manager.selectedWorkspace,
                openWorkspaces: manager.openWorkspaces,
                onDestinationSelected: (id) => setState(() {
                  manager.open(id);
                  manager.select(id);
                }),
              ),
              resources: ResourceWorkspacePorts(),
              profiles: const ProfileWorkspacePorts(),
              automations: AutomationWorkspaceActions(
                onOpenAutomation: (_, _) async {},
                onRenameAutomation: (_, _) async {},
                onDeleteAutomationItem: (_) async {},
                onRepairAutomation: (_, _) async {},
                onCreateAutomation: () async {},
                onDeleteAutomation: (_) async {},
              ),
              support: const WorkspaceSupportPorts(),
              interfacePreferences: prefs,
              commands: commands,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(
        find.byKey(const ValueKey('workspace-document-tabs')),
        findsNothing,
      );

      await tester.tap(find.text('Chat Commands'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(manager.selectedWorkspace, WorkspaceIds.chatCommands);

      await tester.tap(find.text('Queues'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(manager.selectedWorkspace, WorkspaceIds.queues);
      expect(tester.takeException(), isNull);
    },
  );
}
